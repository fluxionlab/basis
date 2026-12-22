#import <Foundation/Foundation.h>

#include "abi.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const BasisUIBackendErrorDomain;

typedef NS_ERROR_ENUM(BasisUIBackendErrorDomain, BasisUIBackendErrorCode) {
    BasisUIBackendErrorInvalidPath = 1,
    BasisUIBackendErrorOpenFailed = 2,
    BasisUIBackendErrorMissingSymbol = 3,
    BasisUIBackendErrorSymbolCollision = 4,
};

@interface BasisUIBackend : NSObject {
@public
    void (* _Nullable fn_moonbit_init)(void);
    moonbit_bytes_t _Nullable (* _Nullable fn_moonbit_make_bytes_raw)(int32_t);
    void (* _Nullable fn_moonbit_decref)(void *);
    void (* _Nullable fn_basis_ui_install)(BasisUiCallbacks);
    void (* _Nullable fn_basis_ui_register_wake)(int32_t, BasisUiWakeFn, void *);
    void (* _Nullable fn_basis_ui_unregister_wake)(int32_t, void *);
    void (* _Nullable fn_basis_ui_unregister_wake_all)(int32_t);
    int32_t (* _Nullable fn_basis_ui_select_root)(int32_t);
    int32_t (* _Nullable fn_basis_ui_mount)(
        int32_t, double, double, double, int32_t, double, double, double, double);
    int32_t (* _Nullable fn_basis_ui_enqueue_event)(int32_t, moonbit_bytes_t, int32_t);
    int32_t (* _Nullable fn_basis_ui_canvas_pointer)(
        int32_t, int32_t, int32_t, int32_t, int32_t, double, double);
    int32_t (* _Nullable fn_basis_ui_flush)(int32_t);
    int32_t (* _Nullable fn_basis_ui_reconnect)(
        int32_t, int32_t, double, double, double, int32_t, double, double, double, double);
    int32_t (* _Nullable fn_basis_ui_reconnect_ext)(
        int32_t, int32_t, double, double, double, int32_t, double, double, double, double, double, double);
    int32_t (* _Nullable fn_basis_ui_dispose)(int32_t);
    int32_t (* _Nullable fn_basis_ui_stat)(int32_t, int32_t);
}

@property (nonatomic, readonly) BOOL isDynamic;
@property (nonatomic, readonly) BOOL isOpen;
@property (nonatomic, copy, readonly, nullable) NSString *dylibPath;
@property (nonatomic, readonly) BOOL moonbitInitialized;

+ (instancetype)staticBackend;

#if TARGET_OS_SIMULATOR
+ (nullable instancetype)loadDylibAtPath:(NSString *)path
                                   error:(NSError * _Nullable * _Nullable)outError;
#endif

- (instancetype)init NS_UNAVAILABLE;
- (void)ensureMoonBitInitialized;
- (BOOL)closeDynamicLibrary;

@end

NS_ASSUME_NONNULL_END
