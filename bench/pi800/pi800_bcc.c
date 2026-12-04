/* pi800 for bcc (8088, MS-DOS .COM): the original program (pi800.c, unchanged) behind a printf that writes the four digits of "%.4ld"
 * (the printf of bcc has no precision for %ld: it left the zero out).  version 1.0 (2026-12-04) */
#include <stdio.h>
int pr4(fmt, v)
char *fmt;
long v;
{
    char b[5];
    int i;
    for (i = 3; i >= 0; i--) { b[i] = '0' + (int)(v % 10); v /= 10; }
    b[4] = 0;
    fputs(b, stdout);
    return 0;
}
#define printf pr4
#include "pi800.c"
