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

static void OTBootstrapPython(void) {
    if (sBootstrapped) return;
    sBootstrapped = YES;

    NSBundle *bundle = [NSBundle mainBundle];
    NSString *root = bundle.bundlePath;
    NSString *pythonHome = [root stringByAppendingPathComponent:@"python"];
    NSString *appPath = [root stringByAppendingPathComponent:@"app"];
    NSString *certPath = [root stringByAppendingPathComponent:@"app/certifi/cacert.pem"];
    NSString *execPath = bundle.executablePath;

    setenv("OFFTUBE_HOME", NSHomeDirectory().UTF8String, 1);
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
    sEventHandler = [handler copy];
    dispatch_async(sBridgeQueue, ^{
        OTBootstrapPython();
        if (sVaultHandle) {
            [self sendCommand:@{@"op": @"ready"}];
        }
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
