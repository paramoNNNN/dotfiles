/* Embed Python so TCC sees this signed app, not a shell or interpreter child. */
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <mach-o/dyld.h>
#include <limits.h>

int main(int argc, char **argv) {
    char executable[PATH_MAX], resource[PATH_MAX];
    uint32_t size = sizeof(executable);
    if (_NSGetExecutablePath(executable, &size) != 0) return 1;
    char *slash = strrchr(executable, '/');
    if (!slash) return 1;
    *slash = '\0';
    if (snprintf(resource, sizeof(resource), "%s/../Resources/capture.py", executable)
        >= (int)sizeof(resource)) return 1;

    setenv("PYTHONHOME", PYTHON_HOME, 1);
    setenv("PYTHONPATH", PYTHON_PACKAGES, 1);
    setenv("NIX_PYTHONPATH", PYTHON_PACKAGES, 1);
    setenv("NIX_PYTHONPREFIX", PYTHON_ENV, 1);
    setenv("PYTHONNOUSERSITE", "1", 1);
    setenv("PATH", CAPTURE_PATH, 1);

    void *python = dlopen(PYTHON_LIBRARY, RTLD_NOW | RTLD_GLOBAL);
    if (!python) {
        fprintf(stderr, "Activity Capture: %s\n", dlerror());
        return 1;
    }
    int (*python_main)(int, char **) = dlsym(python, "Py_BytesMain");
    if (!python_main) return 1;
    char **arguments = calloc((size_t)argc + 3, sizeof(char *));
    if (!arguments) return 1;
    arguments[0] = argv[0];
    arguments[1] = resource;
    if (argc == 1) arguments[2] = "run";
    else for (int i = 1; i < argc; i++) arguments[i + 1] = argv[i];
    int result = python_main(argc == 1 ? 3 : argc + 1, arguments);
    free(arguments);
    return result;
}
