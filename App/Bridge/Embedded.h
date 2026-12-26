// CPython 3.13 embedding ABI. The link step resolves these against the device framework.
typedef struct _object PyObject;
typedef PyObject *(*PyCFunction)(PyObject *, PyObject *);
typedef struct { const char *name; PyCFunction method; int flags; const char *doc; } PyMethodDef;
enum { METH_O = 0x0008 };
extern void Py_InitializeEx(int);
extern int PyGILState_Ensure(void);
extern void PyGILState_Release(int);
extern void *PyEval_SaveThread(void);
extern PyObject *PyImport_AddModule(const char *);
extern int PyModule_AddFunctions(PyObject *, PyMethodDef *);
extern int PyRun_SimpleStringFlags(const char *, void *);
extern PyObject *PyObject_CallFunction(PyObject *, const char *, ...);
extern PyObject *PyObject_GetAttrString(PyObject *, const char *);
extern PyObject *PyLong_FromLong(long);
extern void Py_DecRef(PyObject *);
extern const char *PyUnicode_AsUTF8(PyObject *);
extern void PyErr_Print(void);
