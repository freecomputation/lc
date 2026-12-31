/* SPDX-License-Identifier: AGPL-3.0-only */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

enum { MAX_ARGS = 64, MAX_HEADER = 4096 };
static char header[MAX_HEADER];

static void
fail(int status, const char *message)
{
    fprintf(stderr, "lc: %s\n", message);
    exit(status);
}

static unsigned
digit(char ch)
{
    if (ch >= '0' && ch <= '9')
        return (unsigned)(ch - '0');
    if (ch >= 'a' && ch <= 'f')
        return (unsigned)(ch - 'a' + 10);
    fail(65, "invalid request encoding");
    return 0;
}

int
main(void)
{
    char *args[MAX_ARGS + 1];
    char *env[] = { "PATH=/usr/bin:/bin", "LC_ALL=C", NULL };
    const char *path = NULL;
    if (getuid() == 0 || geteuid() == 0)
        fail(77, "use an unprivileged guest account");
    const char *request = getenv("SSH_ORIGINAL_COMMAND");
    if (!request || strncmp(request, "LC1 ", 4) != 0)
        fail(65, "unsupported request");
    request += 4;
    size_t len = strlen(request);
    if (!len || len % 2 || len > 2 * sizeof header)
        fail(65, "invalid request length");
    int argc = 0;
    for (size_t i = 0; i < len / 2; ++i) {
        if (i == 0 || !header[i - 1]) {
            if (argc == MAX_ARGS)
                fail(65, "too many arguments");
            args[argc++] = header + i;
        }
        header[i] = (char)((digit(request[2*i]) << 4) | digit(request[2*i+1]));
    }
    if (header[len / 2 - 1] != 0)
        fail(65, "unterminated argument");
    args[argc] = NULL;

    if (!strcmp(args[0], "@list") && argc == 1) {
        puts("cat\necho\ngrep\nuname\nwc");
        return 0;
    }
    if (!strcmp(args[0], "cat") && argc == 1)
        path = "/bin/cat";
    else if (!strcmp(args[0], "echo"))
        path = "/bin/echo";
    else if (!strcmp(args[0], "grep") && argc == 3 && !strcmp(args[1], "-F")) {
        /* Always bind the pattern to -e, even when it begins with a dash. */
        args[3] = args[2];
        args[2] = "-e";
        args[4] = NULL;
        path = "/bin/grep";
    }
    else if (!strcmp(args[0], "uname") && (argc == 1 ||
        (argc == 2 && (!strcmp(args[1], "-s") || !strcmp(args[1], "-m") ||
                       !strcmp(args[1], "-r")))))
        path = "/bin/uname";
    else if (!strcmp(args[0], "wc") && (argc == 1 ||
        (argc == 2 && (!strcmp(args[1], "-l") || !strcmp(args[1], "-w") ||
                       !strcmp(args[1], "-c")))))
        path = "/usr/bin/wc";
    else
        fail(64, "unsupported program or arguments");

    execve(path, args, env);
    perror("lc: execve");
    return 126;
}
