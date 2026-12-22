#import "BasisUIBackend.h"

#include <TargetConditionals.h>
#include <stddef.h>

#if TARGET_OS_SIMULATOR
#include <dlfcn.h>
#endif

NSErrorDomain const BasisUIBackendErrorDomain = @"lab.fluxion.basis.ui.backend";

@interface BasisUIBackend () {
    BOOL _isDynamic;
    BOOL _moonbitInitialized;
#if TARGET_OS_SIMULATOR
    void *_dlHandle;
#endif
    NSString *_dylibPath;
}

- (instancetype)initStatic NS_DESIGNATED_INITIALIZER;
#if TARGET_OS_SIMULATOR
- (instancetype)initDynamicWithHandle:(void *)handle
                            dylibPath:(NSString *)dylibPath NS_DESIGNATED_INITIALIZER;
#endif
- (void)clearFunctionTable;

@end

@implementation BasisUIBackend

- (instancetype)initStatic {
    self = [super init];
    if (self != nil) {
        _isDynamic = NO;
        _moonbitInitialized = NO;
#if TARGET_OS_SIMULATOR
        _dlHandle = NULL;
#endif
        _dylibPath = nil;
        self->fn_moonbit_init = &moonbit_init;
        self->fn_moonbit_make_bytes_raw = &moonbit_make_bytes_raw;
        self->fn_moonbit_decref = &moonbit_decref;
        self->fn_basis_ui_install = &basis_ui_install;
        self->fn_basis_ui_register_wake = &basis_ui_register_wake;
        self->fn_basis_ui_unregister_wake = &basis_ui_unregister_wake;
        self->fn_basis_ui_unregister_wake_all = &basis_ui_unregister_wake_all;
        self->fn_basis_ui_select_root = &basis_ui_select_root;
        self->fn_basis_ui_mount = &basis_ui_mount;
        self->fn_basis_ui_enqueue_event = &basis_ui_enqueue_event;
        self->fn_basis_ui_canvas_pointer = &basis_ui_canvas_pointer;
        self->fn_basis_ui_flush = &basis_ui_flush;
        self->fn_basis_ui_reconnect = &basis_ui_reconnect;
        self->fn_basis_ui_reconnect_ext = &basis_ui_reconnect_ext;
        self->fn_basis_ui_dispose = &basis_ui_dispose;
        self->fn_basis_ui_stat = &basis_ui_stat;
    }
    return self;
}

#if TARGET_OS_SIMULATOR
- (instancetype)initDynamicWithHandle:(void *)handle dylibPath:(NSString *)dylibPath {
    self = [super init];
    if (self != nil) {
        _isDynamic = YES;
        _moonbitInitialized = NO;
        _dlHandle = handle;
        _dylibPath = [dylibPath copy];
    }
    return self;
}
#endif

- (void)clearFunctionTable {
    self->fn_moonbit_init = NULL;
    self->fn_moonbit_make_bytes_raw = NULL;
    self->fn_moonbit_decref = NULL;
    self->fn_basis_ui_install = NULL;
    self->fn_basis_ui_register_wake = NULL;
    self->fn_basis_ui_unregister_wake = NULL;
    self->fn_basis_ui_unregister_wake_all = NULL;
    self->fn_basis_ui_select_root = NULL;
    self->fn_basis_ui_mount = NULL;
    self->fn_basis_ui_enqueue_event = NULL;
    self->fn_basis_ui_canvas_pointer = NULL;
    self->fn_basis_ui_flush = NULL;
    self->fn_basis_ui_reconnect = NULL;
    self->fn_basis_ui_reconnect_ext = NULL;
    self->fn_basis_ui_dispose = NULL;
    self->fn_basis_ui_stat = NULL;
}

+ (instancetype)staticBackend {
    static BasisUIBackend *sStaticBackend = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sStaticBackend = [[BasisUIBackend alloc] initStatic];
    });
    return sStaticBackend;
}

- (BOOL)isDynamic {
    return _isDynamic;
}

- (BOOL)isOpen {
    if (!_isDynamic) {
        return YES;
    }
#if TARGET_OS_SIMULATOR
    return _dlHandle != NULL;
#else
    return NO;
#endif
}

- (nullable NSString *)dylibPath {
    return _dylibPath;
}

- (BOOL)moonbitInitialized {
    return _moonbitInitialized;
}

- (void)ensureMoonBitInitialized {
    if (!_isDynamic) {
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            if (self->fn_moonbit_init != NULL) {
                self->fn_moonbit_init();
            }
            self->_moonbitInitialized = YES;
        });
        return;
    }
    // Dynamic libraries each own an independent MoonBit runtime image and must
    // call their own moonbit_init() exactly once per loaded backend instance.
    if (!_moonbitInitialized && self->fn_moonbit_init != NULL) {
        _moonbitInitialized = YES;
        self->fn_moonbit_init();
    }
}

- (BOOL)closeDynamicLibrary {
    if (!_isDynamic) {
        return YES;
    }
#if TARGET_OS_SIMULATOR
    void *handle = _dlHandle;
    if (handle == NULL) {
        return YES;
    }
    _dlHandle = NULL;
    [self clearFunctionTable];
    int rc = dlclose(handle);
    return rc == 0;
#else
    [self clearFunctionTable];
    return YES;
#endif
}

- (void)dealloc {
#if TARGET_OS_SIMULATOR
    if (_isDynamic && _dlHandle != NULL) {
        (void)[self closeDynamicLibrary];
    }
#endif
}

#if TARGET_OS_SIMULATOR
static NSError *makeBackendError(BasisUIBackendErrorCode code, NSString *message) {
    return [NSError errorWithDomain:BasisUIBackendErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : message ?: @"Backend error"}];
}

static BOOL resolveIsolatedSymbol(
    void *handle,
    const char *symName,
    const void *staticAddr,
    void **outAddr,
    NSError * _Nullable * _Nullable outError) {
    dlerror();
    void *addr = dlsym(handle, symName);
    const char *err = dlerror();
    if (addr == NULL || err != NULL) {
        if (outError != NULL) {
            *outError = makeBackendError(
                BasisUIBackendErrorMissingSymbol,
                [NSString stringWithFormat:@"Missing symbol '%s' in dylib: %s",
                                           symName,
                                           err != NULL ? err : "NULL"]);
        }
        return NO;
    }
    if (addr == staticAddr) {
        if (outError != NULL) {
            *outError = makeBackendError(
                BasisUIBackendErrorSymbolCollision,
                [NSString stringWithFormat:
                              @"Symbol '%s' resolved to host static binary address instead of dylib",
                              symName]);
        }
        return NO;
    }
    *outAddr = addr;
    return YES;
}

static BOOL basisUIStringHasEmbeddedNUL(NSString *str) {
    NSUInteger len = str.length;
    for (NSUInteger i = 0U; i < len; i++) {
        if ([str characterAtIndex:i] == 0) {
            return YES;
        }
    }
    return NO;
}

+ (nullable instancetype)loadDylibAtPath:(NSString *)path
                                   error:(NSError * _Nullable * _Nullable)outError {
    if (path == nil || path.length == 0U || basisUIStringHasEmbeddedNUL(path)) {
        if (outError != NULL) {
            *outError = makeBackendError(BasisUIBackendErrorInvalidPath, @"Invalid empty or NUL dylib path");
        }
        return nil;
    }
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir] || isDir) {
        if (outError != NULL) {
            *outError = makeBackendError(
                BasisUIBackendErrorInvalidPath,
                [NSString stringWithFormat:@"Dylib file does not exist: %@", path]);
        }
        return nil;
    }

    const char *cPath = path.fileSystemRepresentation;
    if (cPath == NULL || cPath[0] == '\0') {
        if (outError != NULL) {
            *outError = makeBackendError(BasisUIBackendErrorInvalidPath, @"Invalid dylib filesystem path");
        }
        return nil;
    }

    dlerror();
    void *handle = dlopen(cPath, RTLD_NOW | RTLD_LOCAL);
    if (handle == NULL) {
        const char *err = dlerror();
        if (outError != NULL) {
            *outError = makeBackendError(
                BasisUIBackendErrorOpenFailed,
                [NSString stringWithFormat:@"dlopen failed for %@: %s",
                                           path,
                                           err != NULL ? err : "unknown error"]);
        }
        return nil;
    }

    BasisUIBackend *backend = [[BasisUIBackend alloc] initDynamicWithHandle:handle dylibPath:path];
    void *sym = NULL;

#define RESOLVE_SYM(name)                                                                          \
    do {                                                                                           \
        if (!resolveIsolatedSymbol(handle, #name, (const void *)&name, &sym, outError)) {          \
            (void)[backend closeDynamicLibrary];                                                   \
            return nil;                                                                            \
        }                                                                                          \
        backend->fn_##name = (__typeof__(backend->fn_##name))sym;                                  \
    } while (0)

    RESOLVE_SYM(moonbit_init);
    RESOLVE_SYM(moonbit_make_bytes_raw);
    RESOLVE_SYM(moonbit_decref);
    RESOLVE_SYM(basis_ui_install);
    RESOLVE_SYM(basis_ui_register_wake);
    RESOLVE_SYM(basis_ui_unregister_wake);
    RESOLVE_SYM(basis_ui_unregister_wake_all);
    RESOLVE_SYM(basis_ui_select_root);
    RESOLVE_SYM(basis_ui_mount);
    RESOLVE_SYM(basis_ui_enqueue_event);
    RESOLVE_SYM(basis_ui_canvas_pointer);
    RESOLVE_SYM(basis_ui_flush);
    RESOLVE_SYM(basis_ui_reconnect);
    RESOLVE_SYM(basis_ui_reconnect_ext);
    RESOLVE_SYM(basis_ui_dispose);
    RESOLVE_SYM(basis_ui_stat);

#undef RESOLVE_SYM

    return backend;
}
#endif

@end
