// Ajudante do "Tocando agora": lê o MediaRemote (o que o widget Tocando da Central de Controle mostra) e manda
// cada mudança para o app como uma linha de JSON no stdout; recebe comandos (tocar, pausar, próxima...) no stdin.
//
// Desde o macOS 15.4 o MediaRemote só responde a processos da Apple. Por isso o app não o chama direto: roda o
// /usr/bin/perl do sistema, que carrega esta biblioteca (mesma técnica do projeto mediaremote-adapter).
// Gerada pelo scripts/build-app.sh em Contents/Resources/NowPlayingBridge.dylib.
#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#include <dlfcn.h>

typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*GetPidFn)(dispatch_queue_t, void (^)(int));
typedef void (*GetPlayingFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*RegisterFn)(dispatch_queue_t);
typedef Boolean (*SendCommandFn)(int, CFDictionaryRef);
typedef void (*SetElapsedFn)(double);
typedef pid_t (*ResponsibleFn)(pid_t);

static GetInfoFn getInfo;
static GetPidFn getPid;
static GetPlayingFn getPlaying;
static SendCommandFn sendCommand;
static SetElapsedFn setElapsed;
static ResponsibleFn responsiblePid;

/// Capa já mandada (o MediaRemote repete os mesmos bytes a cada leitura).
static NSString *lastArtworkKey;
static NSString *lastArtwork;

static const CGFloat kArtworkSize = 320;

static void writeLine(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

/// O app dono do processo: o vídeo do navegador e os apps feitos com WebKit tocam por um processo auxiliar
/// ("Kaset Graphics and Media", com.apple.WebKit.GPU).
static NSRunningApplication *owningApp(pid_t pid) {
    if (pid <= 0) return nil;
    NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
    BOOL helper = !app || !app.bundleURL || [app.bundleIdentifier hasPrefix:@"com.apple.WebKit"];
    if (!helper) return app;
    if (responsiblePid) {
        pid_t owner = responsiblePid(pid);
        NSRunningApplication *parent = owner > 0 && owner != pid ? [NSRunningApplication runningApplicationWithProcessIdentifier:owner] : nil;
        if (parent) return parent;
    }
    NSString *name = app.localizedName;
    if (name.length) {
        for (NSRunningApplication *candidate in NSWorkspace.sharedWorkspace.runningApplications) {
            if (candidate.activationPolicy == NSApplicationActivationPolicyRegular && candidate.localizedName.length &&
                [name hasPrefix:candidate.localizedName]) return candidate;
        }
    }
    return app;
}

/// Capa em JPEG de até 320 px, em base64 (o MediaRemote manda até TIFF sem compressão de 1 MB dizendo que é JPEG).
static NSString *artworkBase64(NSData *data, CGSize *size) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return nil;
    NSDictionary *options = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @(kArtworkSize),
        (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
    };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (!image) return nil;
    *size = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
    NSMutableData *jpeg = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)jpeg, CFSTR("public.jpeg"), 1, NULL);
    if (destination) {
        CGImageDestinationAddImage(destination, image, (__bridge CFDictionaryRef)@{ (id)kCGImageDestinationLossyCompressionQuality: @0.8 });
        CGImageDestinationFinalize(destination);
        CFRelease(destination);
    }
    CGImageRelease(image);
    return jpeg.length ? [jpeg base64EncodedStringWithOptions:0] : nil;
}

static id numberOrNull(id value) {
    return [value isKindOfClass:NSNumber.class] ? value : NSNull.null;
}

static id stringOrNull(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : NSNull.null;
}

static void emitState(void) {
    getPid(dispatch_get_main_queue(), ^(int pid) {
        getPlaying(dispatch_get_main_queue(), ^(Boolean playing) {
            getInfo(dispatch_get_main_queue(), ^(CFDictionaryRef raw) {
                NSDictionary *info = (__bridge NSDictionary *)raw;
                NSMutableDictionary *out = [NSMutableDictionary dictionaryWithObject:@"state" forKey:@"type"];
                NSRunningApplication *app = owningApp(pid);
                if (!info.count && !app) {
                    out[@"empty"] = @YES;
                    writeLine(out);
                    return;
                }
                out[@"bundleId"] = stringOrNull(app.bundleIdentifier);
                out[@"appName"] = stringOrNull(app.localizedName);
                out[@"playing"] = @(playing);
                out[@"title"] = stringOrNull(info[@"kMRMediaRemoteNowPlayingInfoTitle"]);
                out[@"artist"] = stringOrNull(info[@"kMRMediaRemoteNowPlayingInfoArtist"]);
                out[@"album"] = stringOrNull(info[@"kMRMediaRemoteNowPlayingInfoAlbum"]);
                out[@"duration"] = numberOrNull(info[@"kMRMediaRemoteNowPlayingInfoDuration"]);
                out[@"elapsed"] = numberOrNull(info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"]);
                out[@"rate"] = numberOrNull(info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"]);
                id timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                out[@"timestamp"] = [timestamp isKindOfClass:NSDate.class] ? @([timestamp timeIntervalSince1970]) : NSNull.null;
                out[@"itemId"] = stringOrNull([info[@"kMRMediaRemoteNowPlayingInfoContentItemIdentifier"] description]);

                NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                if ([artwork isKindOfClass:NSData.class] && artwork.length) {
                    id identifier = info[@"kMRMediaRemoteNowPlayingInfoArtworkIdentifier"];
                    NSString *key = [NSString stringWithFormat:@"%@:%lu", identifier ?: @"", (unsigned long)artwork.length];
                    if (![key isEqualToString:lastArtworkKey]) {
                        CGSize size = CGSizeZero;
                        NSString *encoded = artworkBase64(artwork, &size);
                        lastArtworkKey = key;
                        lastArtwork = encoded;
                        if (encoded) {
                            out[@"artwork"] = encoded;
                            out[@"artworkWidth"] = @(size.width);
                            out[@"artworkHeight"] = @(size.height);
                        }
                    }
                    out[@"artworkKey"] = lastArtwork ? key : NSNull.null;
                }
                writeLine(out);
            });
        });
    });
}

/// Comandos do MediaRemote (MRMediaRemoteCommand).
static int commandNumber(NSString *name) {
    NSDictionary *commands = @{ @"play": @0, @"pause": @1, @"toggle": @2, @"next": @4, @"previous": @5 };
    NSNumber *number = commands[name];
    return number ? number.intValue : -1;
}

static void runCommand(NSString *line) {
    NSArray *parts = [[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsSeparatedByString:@" "];
    NSString *name = parts.firstObject;
    BOOL ok = NO;
    if ([name isEqualToString:@"seek"] && parts.count > 1 && setElapsed) {
        double position = [parts[1] doubleValue];
        if (isfinite(position) && position >= 0) {
            setElapsed(position);
            ok = YES;
        }
    } else if ([name isEqualToString:@"refresh"]) {
        lastArtworkKey = nil; // manda a capa de novo
        ok = YES;
    } else {
        int command = commandNumber(name);
        if (command >= 0 && sendCommand) ok = sendCommand(command, NULL);
    }
    writeLine(@{ @"type": @"command", @"command": name ?: @"", @"ok": @(ok) });
    emitState();
}

static dispatch_source_t stdinSource;

static void listenStdin(void) {
    static NSMutableData *buffer;
    buffer = [NSMutableData data];
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(source, ^{
        char chunk[1024];
        ssize_t count = read(STDIN_FILENO, chunk, sizeof chunk);
        if (count <= 0) exit(0); // o app fechou o cano: sai junto, sem ficar órfão
        [buffer appendBytes:chunk length:count];
        while (YES) {
            NSRange newline = [buffer rangeOfData:[NSData dataWithBytes:"\n" length:1] options:0 range:NSMakeRange(0, buffer.length)];
            if (newline.location == NSNotFound) break;
            NSData *lineData = [buffer subdataWithRange:NSMakeRange(0, newline.location)];
            [buffer replaceBytesInRange:NSMakeRange(0, newline.location + 1) withBytes:NULL length:0];
            NSString *line = [[NSString alloc] initWithData:lineData encoding:NSUTF8StringEncoding];
            if (line.length) runCommand(line);
        }
    });
    dispatch_resume(source);
    stdinSource = source; // segura a fonte viva
}

static void run(void) {
    void *media = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!media) {
        writeLine(@{ @"type": @"error", @"message": @"MediaRemote indisponível" });
        exit(2);
    }
    getInfo = (GetInfoFn)dlsym(media, "MRMediaRemoteGetNowPlayingInfo");
    getPid = (GetPidFn)dlsym(media, "MRMediaRemoteGetNowPlayingApplicationPID");
    getPlaying = (GetPlayingFn)dlsym(media, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    sendCommand = (SendCommandFn)dlsym(media, "MRMediaRemoteSendCommand");
    setElapsed = (SetElapsedFn)dlsym(media, "MRMediaRemoteSetElapsedTime");
    responsiblePid = (ResponsibleFn)dlsym(RTLD_DEFAULT, "responsibility_get_pid_responsible_for_pid");
    RegisterFn registerForNotifications = (RegisterFn)dlsym(media, "MRMediaRemoteRegisterForNowPlayingNotifications");
    if (!getInfo || !getPid || !getPlaying || !registerForNotifications) {
        writeLine(@{ @"type": @"error", @"message": @"MediaRemote sem as funções esperadas" });
        exit(2);
    }
    registerForNotifications(dispatch_get_main_queue());
    for (NSString *name in @[ @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                              @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                              @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification" ]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(NSNotification *note) { emitState(); }];
    }
    listenStdin();
    writeLine(@{ @"type": @"ready" });
    emitState();
    // Rede de segurança: alguns apps não avisam todas as mudanças. A cada 5 s, uma leitura (a capa só vai se mudou).
    [NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(NSTimer *timer) { emitState(); }];
    [NSRunLoop.mainRunLoop run];
}

/// Chamado pelo perl (DynaLoader trata como XSUB; os argumentos são ignorados). Não volta.
void boot_NowPlayingBridge(void *interpreter, void *cv) {
    @autoreleasepool { run(); }
}
