/* pi800 for Alcyon C (CP/M-68K 1.3, MC68008): the same algorithm as pi800.c, with two changes that the compiler needs.
 * 1. The remainder of a long by an int variable (and by a cast of it) is wrong in Alcyon C when the quotient does not fit in 16 bits
 *    (2857142 % g with g = 5 gives 43; with a constant or a long variable it is right): d % g is written with a long variable h = g,
 *    and the side effects of d % --g and d /= g-- are written as statements.
 * 2. "%.4ld" is written by hand: the printf of Alcyon C has no precision.
 * The loops, the arithmetic (long and int) and their order are those of the original.  version 1.2 (2026-12-04) */
int b, c = 2800, g;
long a = 10000, d, e, h;
int f[2801];
pr4(v)
long v;
{
    int i;
    char s[5];
    for (i = 3; i >= 0; i--) { s[i] = '0' + (int)(v % 10); v /= 10; }
    s[4] = 0;
    printf("%s", s);
}
main()
{
    for (; b - c;) f[b++] = a / 5;
    for (; d = 0, g = c * 2; c -= 14, pr4(e + d / a), e = d % a)
        for (b = c;;) {
            d += f[b] * a;
            --g;
            h = g;
            f[b] = d % h;
            d /= g;
            g--;
            if (--b == 0) break;
            d *= b;
        }
}
