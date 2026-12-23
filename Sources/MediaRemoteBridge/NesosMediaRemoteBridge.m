#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <unistd.h>
#include "NesosMediaRemoteBridge.h"

typedef void (*MRGetNowPlayingInfo)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*MRGetIsPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef void (*MRGetPID)(dispatch_queue_t, void (^)(int));
typedef void (*MRRegisterForNotifications)(dispatch_queue_t);
typedef Boolean (*MRSendCommand)(int, CFDictionaryRef);
typedef void (*MRSetElapsedTime)(double);

static void *mediaRemote;
static unsigned long generation;
static dispatch_source_t parentWatch;

static void *symbol(const char *name) {
    void *pointer = dlsym(mediaRemote, name);
    if (!pointer) {
        fprintf(stderr, "nesos: missing %s\n", name);
        exit(2);
    }
    return pointer;
}

static void emit(NSDictionary *payload) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void copy(NSDictionary *from, NSString *key, NSMutableDictionary *to, NSString *name, Class type) {
    id value = from[key];
    if ([value isKindOfClass:type]) to[name] = value;
}

static void publish(void) {
    dispatch_queue_t main = dispatch_get_main_queue();
    MRGetNowPlayingInfo getInfo = symbol("MRMediaRemoteGetNowPlayingInfo");
    MRGetPID getPID = symbol("MRMediaRemoteGetNowPlayingApplicationPID");
    MRGetIsPlaying getIsPlaying = symbol("MRMediaRemoteGetNowPlayingApplicationIsPlaying");

    getInfo(main, ^(NSDictionary *info) {
        getPID(main, ^(int pid) {
            getIsPlaying(main, ^(Boolean playing) {
                NSMutableDictionary *out = [NSMutableDictionary dictionary];
                out[@"pid"] = @(pid);
                out[@"playing"] = playing ? @YES : @NO;
                copy(info, @"kMRMediaRemoteNowPlayingInfoTitle", out, @"title", [NSString class]);
                copy(info, @"kMRMediaRemoteNowPlayingInfoArtist", out, @"artist", [NSString class]);
                copy(info, @"kMRMediaRemoteNowPlayingInfoAlbum", out, @"album", [NSString class]);
                copy(info, @"kMRMediaRemoteNowPlayingInfoDuration", out, @"duration", [NSNumber class]);
                copy(info, @"kMRMediaRemoteNowPlayingInfoElapsedTime", out, @"elapsed", [NSNumber class]);
                copy(info, @"kMRMediaRemoteNowPlayingInfoPlaybackRate", out, @"rate", [NSNumber class]);
                id timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                if ([timestamp isKindOfClass:[NSDate class]]) {
                    out[@"timestamp"] = @([(NSDate *)timestamp timeIntervalSince1970]);
                }
                id artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                if ([artwork isKindOfClass:[NSData class]]) {
                    out[@"artwork"] = [(NSData *)artwork base64EncodedStringWithOptions:0];
                }
                emit(out);
            });
        });
    });
}

static void schedulePublish(void) {
    unsigned long current = ++generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 80 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (current == generation) publish();
    });
}

static void stream(void) {
    MRRegisterForNotifications registerForNotifications = symbol("MRMediaRemoteRegisterForNowPlayingNotifications");
    registerForNotifications(dispatch_get_main_queue());

    NSArray *names = @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
    ];
    for (NSString *name in names) {
        [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
            schedulePublish();
        }];
    }

    pid_t parent = getppid();
    parentWatch = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(parentWatch, DISPATCH_TIME_NOW, NSEC_PER_SEC, NSEC_PER_SEC / 4);
    dispatch_source_set_event_handler(parentWatch, ^{
        if (getppid() != parent) exit(0);
    });
    dispatch_resume(parentWatch);

    publish();
    dispatch_main();
}

static void send(void) {
    const char *command = getenv("NESOS_COMMAND");
    if (!command) exit(1);
    MRSendCommand sendCommand = symbol("MRMediaRemoteSendCommand");
    sendCommand(atoi(command), NULL);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.3, false);
}

/// Looks at the player until it does what was asked, then prints its state. A player can ignore a command without a word.
static void settle(Boolean wanted, int look) {
    dispatch_queue_t main = dispatch_get_main_queue();
    MRGetIsPlaying getIsPlaying = symbol("MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    MRSendCommand sendCommand = symbol("MRMediaRemoteSendCommand");
    getIsPlaying(main, ^(Boolean playing) {
        if (playing == wanted || look == 16) {
            publish();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), main, ^{ exit(0); });
            return;
        }
        // Every player knows the toggle. Some only wake up for the command itself.
        if (look == 0) sendCommand(2, NULL);
        if (look == 8) sendCommand(wanted ? 0 : 1, NULL);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), main, ^{ settle(wanted, look + 1); });
    });
}

static void setPlaying(void) {
    const char *wanted = getenv("NESOS_PLAYING");
    if (!wanted) exit(1);
    settle(atoi(wanted) != 0, 0);
    dispatch_main();
}

static void seek(void) {
    const char *position = getenv("NESOS_POSITION");
    if (!position) exit(1);
    MRSetElapsedTime setElapsedTime = symbol("MRMediaRemoteSetElapsedTime");
    setElapsedTime(atof(position));
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.3, false);
}

void nesos_main(void *perl, void *cv) {
    @autoreleasepool {
        mediaRemote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
        if (!mediaRemote) exit(2);
        const char *mode = getenv("NESOS_MODE");
        if (mode && strcmp(mode, "send") == 0) {
            send();
        } else if (mode && strcmp(mode, "playing") == 0) {
            setPlaying();
        } else if (mode && strcmp(mode, "seek") == 0) {
            seek();
        } else {
            stream();
        }
    }
    exit(0);
}
