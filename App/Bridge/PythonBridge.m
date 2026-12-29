// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
#import "PythonBridge.h"
#include "Embedded.h"

static OTPythonEventHandler sEventHandler = nil;
static PyObject *sVaultHandle = NULL;
static dispatch_queue_t sBridgeQueue = nil;
static BOOL sBootstrapped = NO;

static void OTDispatchEvent(NSDictionary<NSString *, id> *event) {
    OTPythonEventHandler handler = sEventHandler;
    if (!handler || !event) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        handler(event);
    });
}

static PyObject *OTReceiveFromPython(PyObject *unused, PyObject *message) {
    (void)unused;
    @autoreleasepool {
        const char *utf8 = PyUnicode_AsUTF8(message);
        if (!utf8) return NULL;
        NSData *data = [NSData dataWithBytes:utf8 length:strlen(utf8)];
        NSError *error = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
        if ([obj isKindOfClass:[NSDictionary class]]) {
            OTDispatchEvent((NSDictionary<NSString *, id> *)obj);
        }
    }
    return PyLong_FromLong(0);
}

static PyMethodDef sCallbacks[] = {
    {"send", OTReceiveFromPython, METH_O, NULL},
    {NULL, NULL, 0, NULL}
};

static void OTBootstrapPython(NSString * _Nullable vaultPath) {
    if (sBootstrapped) return;
    sBootstrapped = YES;

    NSBundle *bundle = [NSBundle mainBundle];
    NSString *root = bundle.bundlePath;
    NSString *pythonHome = [root stringByAppendingPathComponent:@"python"];
    NSString *appPath = [root stringByAppendingPathComponent:@"app"];
    NSString *certPath = [root stringByAppendingPathComponent:@"app/certifi/cacert.pem"];
    NSString *execPath = bundle.executablePath;

    setenv("OFFTUBE_HOME", NSHomeDirectory().UTF8String, 1);
    if (vaultPath.length > 0 && vaultPath.UTF8String) {
        setenv("OFFTUBE_VAULT_DIR", vaultPath.UTF8String, 1);
    } else {
        unsetenv("OFFTUBE_VAULT_DIR");
    }
    setenv("PYTHONHOME", pythonHome.UTF8String, 1);
    setenv("PYTHONPATH", appPath.UTF8String, 1);
    setenv("PYTHONNOUSERSITE", "1", 1);
    setenv("PYTHONDONTWRITEBYTECODE", "1", 1);
    if (execPath.UTF8String) {
        setenv("OFFTUBE_BIN", execPath.UTF8String, 1);
    }
    setenv("SSL_CERT_FILE", certPath.UTF8String, 1);

    Py_InitializeEx(0);
    PyObject *mainModule = PyImport_AddModule("__main__");
    if (mainModule && PyModule_AddFunctions(mainModule, sCallbacks) == 0 &&
        PyRun_SimpleStringFlags(
            "import os, sys\n"
            "sys.executable = os.environ.get('OFFTUBE_BIN', sys.executable)\n"
            "override = os.path.join(os.environ.get('OFFTUBE_HOME', ''), 'Library', 'Application Support', 'OffTube', 'ytdlp_override')\n"
            "if os.path.isdir(override):\n"
            "    sys.path.insert(0, override)\n"
            "import vault\n"
            "handle = vault.start(send)\n",
            NULL
        ) == 0) {
        sVaultHandle = PyObject_GetAttrString(mainModule, "handle");
    } else {
        PyErr_Print();
        OTDispatchEvent(@{
            @"event": @"failure",
            @"text": @"Could not initialize the embedded Python vault. Make sure all embedded frameworks are signed by iLoader."
        });
    }
    PyEval_SaveThread();
}

@implementation PythonBridge

+ (instancetype)shared {
    static PythonBridge *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[PythonBridge alloc] init];
        sBridgeQueue = dispatch_queue_create("dev.mateo.offtube.python", DISPATCH_QUEUE_SERIAL);
    });
    return instance;
}

- (void)startWithHandler:(OTPythonEventHandler)handler {
    [self startWithVaultPath:nil handler:handler];
}

- (void)startWithVaultPath:(nullable NSString *)vaultPath handler:(OTPythonEventHandler)handler {
    sEventHandler = [handler copy];
    NSString *pathCopy = [vaultPath copy];
    dispatch_async(sBridgeQueue, ^{
        OTBootstrapPython(pathCopy);
        if (sVaultHandle) {
            [self sendCommand:@{@"op": @"ready"}];
        }
    });
}

- (void)switchVaultPath:(NSString *)vaultPath {
    NSString *pathCopy = [vaultPath copy];
    dispatch_async(sBridgeQueue, ^{
        if (!sBootstrapped) {
            OTBootstrapPython(pathCopy);
            return;
        }
        int gilState = PyGILState_Ensure();
        if (pathCopy.length > 0 && pathCopy.UTF8String) {
            setenv("OFFTUBE_VAULT_DIR", pathCopy.UTF8String, 1);
        } else {
            unsetenv("OFFTUBE_VAULT_DIR");
        }
        PyObject *mainModule = PyImport_AddModule("__main__");
        PyObject *vaultMod = PyImport_AddModule("vault");
        PyObject *switchFn = vaultMod ? PyObject_GetAttrString(vaultMod, "switch") : NULL;
        PyObject *sendFn = mainModule ? PyObject_GetAttrString(mainModule, "send") : NULL;
        if (switchFn && sendFn) {
            PyObject *newHandle = PyObject_CallFunction(switchFn, "sO", pathCopy.UTF8String, sendFn);
            if (newHandle) {
                if (sVaultHandle) Py_DecRef(sVaultHandle);
                sVaultHandle = newHandle;
            } else {
                PyErr_Print();
                OTDispatchEvent(@{@"event": @"notice", @"text": @"Could not switch vault folder."});
            }
        }
        if (switchFn) Py_DecRef(switchFn);
        if (sendFn) Py_DecRef(sendFn);
        PyGILState_Release(gilState);
    });
}

- (void)sendCommand:(NSDictionary<NSString *, id> *)command {
    NSError *error = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:command options:0 error:&error];
    if (!jsonData || error) return;
    NSString *payload = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    if (!payload) return;

    dispatch_async(sBridgeQueue, ^{
        if (!sVaultHandle) {
            OTDispatchEvent(@{
                @"event": @"failure",
                @"text": @"Library backend is unavailable. Check framework signing."
            });
            return;
        }
        int gilState = PyGILState_Ensure();
        PyObject *result = PyObject_CallFunction(sVaultHandle, "s", payload.UTF8String);
        if (result) {
            Py_DecRef(result);
        } else {
            PyErr_Print();
        }
        PyGILState_Release(gilState);
    });
}

@end
