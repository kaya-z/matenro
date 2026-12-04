/* pi800 for CMOC (6809, OS-9): the original program (pi800.c, unchanged) behind a printf that CMOC has: the four digits of "%.4ld".
 * version 1.0 (2026-12-04) */
#include <cmoc.h>
static int pr4(const char *fmt, long v)
{
    char b[5];
    int i;
    for (i = 3; i >= 0; i--) { b[i] = '0' + (int)(v % 10); v /= 10; }
    b[4] = 0;
    printf("%s", b);
    return 0;
}
#define printf pr4
#include "pi800.c"
