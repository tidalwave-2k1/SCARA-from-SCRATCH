/* kinematics.c - SCARA kinematics on a MicroBlaze with the single-precision FPU.
 * Report 3 (Dec 27 - Jan 2).  Prints over the UART Lite.
 *
 * Notes
 *  - xil_printf() cannot print floats, so print_f() below prints a float with 2
 *    decimals using integer math. No special linker flags are needed for printing.
 *  - Every float constant ends in f and only the *f() math functions are used, so
 *    the FPU does the work. A stray double would be slow software emulation.
 *  - L1_CM and L2_CM are placeholders: replace them with your measured link lengths.
 *  - Assumes encoder count 0 = joint angle 0 degrees (the zero_offset block
 *    handles the real offset later) and 1024 counts per revolution.
 *  - The same file also builds on a PC (gcc kinematics.c -lm) for a quick check.
 */
#ifdef __MICROBLAZE__
#include "xil_printf.h"
#else
#include <stdio.h>
#define xil_printf printf
#endif
#include <math.h>

#define L1_CM          20.0f           /* joint 1 axis to joint 2 axis (placeholder) */
#define L2_CM          15.0f           /* joint 2 axis to tool tip     (placeholder) */
#define COUNTS_PER_REV 1024
#define DEG_PER_COUNT  0.3515625f      /* 360/1024, the same 0x3EB40000 used by pos_to_degrees */
#define PI_F           3.14159265f
#define DEG2RAD        (PI_F / 180.0f)
#define RAD2DEG        (180.0f / PI_F)

static void print_f(float v)           /* prints v with 2 decimals */
{
    int whole, frac, neg = 0;
    if (v < 0.0f) { neg = 1; v = -v; }
    whole = (int)v;
    frac  = (int)((v - (float)whole) * 100.0f + 0.5f);
    if (frac >= 100) { whole++; frac -= 100; }
    if (neg && (whole != 0 || frac != 0)) xil_printf("-");   /* no "-0.00" */
    xil_printf("%d.%02d", whole, frac);
}

static unsigned int float_bits(float f)
{
    union { float f; unsigned int u; } b;
    b.f = f;
    return b.u;
}

static float counts_to_deg(int counts)
{
    return (float)(counts & (COUNTS_PER_REV - 1)) * DEG_PER_COUNT;
}

static int deg_to_counts(float deg)
{
    int c = (int)lroundf(deg / DEG_PER_COUNT);
    return c & (COUNTS_PER_REV - 1);   /* wraps negative angles into 0..1023 */
}

/* forward kinematics: joint angles (degrees) -> tool tip x, y */
static void fk(float th1_deg, float th2_deg, float *x, float *y)
{
    float a = th1_deg * DEG2RAD;
    float b = (th1_deg + th2_deg) * DEG2RAD;
    *x = L1_CM * cosf(a) + L2_CM * cosf(b);
    *y = L1_CM * sinf(a) + L2_CM * sinf(b);
}

/* inverse kinematics: x, y -> joint angles (degrees). elbow = +1 or -1.
 * returns 1 if the point is reachable, 0 if it is outside the dashed ring. */
static int ik(float x, float y, int elbow, float *th1_deg, float *th2_deg)
{
    float c2 = (x * x + y * y - L1_CM * L1_CM - L2_CM * L2_CM) / (2.0f * L1_CM * L2_CM);
    float th1, th2;
    if (c2 > 1.0001f || c2 < -1.0001f) return 0;
    if (c2 > 1.0f)  c2 = 1.0f;
    if (c2 < -1.0f) c2 = -1.0f;
    th2 = (float)elbow * acosf(c2);
    th1 = atan2f(y, x) - atan2f(L2_CM * sinf(th2), L1_CM + L2_CM * cosf(th2));
    *th1_deg = th1 * RAD2DEG;
    *th2_deg = th2 * RAD2DEG;
    return 1;
}

int main(void)
{
    static const int   test_counts[3] = { 0, 256, 512 };
    static const int   fk_c1[4] = { 0, 256, 0,   256 };
    static const int   fk_c2[4] = { 0, 0,   256, 256 };
    static const float ik_x[6]  = { 35.0f, 25.0f, 0.0f,  20.0f, -10.0f, 40.0f };
    static const float ik_y[6]  = {  0.0f, 10.0f, 30.0f, 15.0f,  20.0f,  0.0f };
    int i, e, c1, c2;
    float x, y, t1, t2, bx, by, dx, dy;

    xil_printf("\r\n=== SCARA kinematics on MicroBlaze (Report 3) ===\r\n");
    xil_printf("L1 = "); print_f(L1_CM);
    xil_printf(" cm, L2 = "); print_f(L2_CM);
    xil_printf(" cm (placeholders)\r\n");
    xil_printf("1 count = 0.3516 degrees (360 / 1024)\r\n\r\n");

    xil_printf("Test 1: counts to degrees, same math as the Dec 13-19 fabric IP\r\n");
    for (i = 0; i < 3; i++) {
        t1 = counts_to_deg(test_counts[i]);
        xil_printf("  counts %d -> ", test_counts[i]);
        print_f(t1);
        xil_printf(" deg, float bits 0x%08x\r\n", float_bits(t1));
    }

    xil_printf("\r\nTest 2: forward kinematics (joint counts -> x, y)\r\n");
    for (i = 0; i < 4; i++) {
        fk(counts_to_deg(fk_c1[i]), counts_to_deg(fk_c2[i]), &x, &y);
        xil_printf("  J1 %d, J2 %d -> x = ", fk_c1[i], fk_c2[i]);
        print_f(x);
        xil_printf(", y = ");
        print_f(y);
        xil_printf("\r\n");
    }

    xil_printf("\r\nTest 3: inverse kinematics, then forward kinematics as a check\r\n");
    for (i = 0; i < 6; i++) {
        for (e = 1; e >= -1; e -= 2) {
            xil_printf("  target (");
            print_f(ik_x[i]); xil_printf(", "); print_f(ik_y[i]);
            xil_printf(") elbow %c: ", e > 0 ? '+' : '-');
            if (!ik(ik_x[i], ik_y[i], e, &t1, &t2)) {
                xil_printf("unreachable\r\n");
                continue;
            }
            c1 = deg_to_counts(t1);
            c2 = deg_to_counts(t2);
            fk(counts_to_deg(c1), counts_to_deg(c2), &bx, &by);
            dx = bx - ik_x[i];
            dy = by - ik_y[i];
            xil_printf("counts J1 %d, J2 %d -> back at (", c1, c2);
            print_f(bx); xil_printf(", "); print_f(by);
            xil_printf("), error ");
            print_f(sqrtf(dx * dx + dy * dy));
            xil_printf(" cm\r\n");
        }
    }

    xil_printf("\r\nDone.\r\n");
#ifdef __MICROBLAZE__
    while (1) { }
#endif
    return 0;
}
