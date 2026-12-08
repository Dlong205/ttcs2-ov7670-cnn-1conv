#include "xparameters.h"
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xil_types.h"
#include "xtime_l.h"
#include "camera_frame.h"

#include <stdint.h>

#if defined(XPAR_AXIDMA_0_BASEADDR)
#define DMA_BASE XPAR_AXIDMA_0_BASEADDR
#elif defined(XPAR_AXI_DMA_0_BASEADDR)
#define DMA_BASE XPAR_AXI_DMA_0_BASEADDR
#else
#error "AXI DMA base address was not generated in xparameters.h"
#endif

#if defined(XPAR_CONV_AXI_0_S_AXI_BASEADDR)
#define CONV_BASE XPAR_CONV_AXI_0_S_AXI_BASEADDR
#elif defined(XPAR_CONV_AXI_0_BASEADDR)
#define CONV_BASE XPAR_CONV_AXI_0_BASEADDR
#else
#error "Conv AXI-Lite base address was not generated in xparameters.h"
#endif

#define IMAGE_WIDTH 160U
#define IMAGE_HEIGHT 120U
#define OUTPUT_WIDTH (IMAGE_WIDTH - 2U)
#define OUTPUT_HEIGHT (IMAGE_HEIGHT - 2U)
#define INPUT_BYTES (IMAGE_WIDTH * IMAGE_HEIGHT)
#define OUTPUT_PIXELS (OUTPUT_WIDTH * OUTPUT_HEIGHT)
#define OUTPUT_BYTES (OUTPUT_PIXELS * 4U)
#define FILTER_COUNT 4U
#define FILTER_SIZE 9U
#define SHIFT_AMOUNT 3U
#define POST_MODE_ABS 1U

#define DMA_MM2S_DMACR 0x00U
#define DMA_MM2S_DMASR 0x04U
#define DMA_MM2S_SA    0x18U
#define DMA_MM2S_SA_MSB 0x1CU
#define DMA_MM2S_LENGTH 0x28U
#define DMA_S2MM_DMACR 0x30U
#define DMA_S2MM_DMASR 0x34U
#define DMA_S2MM_DA    0x48U
#define DMA_S2MM_DA_MSB 0x4CU
#define DMA_S2MM_LENGTH 0x58U

#define CONV_WEIGHT_BASE 0x000U
#define CONV_BIAS_BASE   0x100U
#define CONV_CONTROL     0x140U
#define CONV_STATUS      0x144U

static const int8_t filter_weights[FILTER_COUNT][FILTER_SIZE] = {
    {-1,  0,  1, -2,  0,  2, -1,  0,  1},
    {-1, -2, -1,  0,  0,  0,  1,  2,  1},
    { 0, -1,  0, -1,  4, -1,  0, -1,  0},
    {-1,  0,  1, -1,  0,  1, -1,  0,  1}
};

static const char *const pattern_names[] = {
    "gradient_x", "gradient_y", "vertical_edge", "horizontal_edge",
    "diagonal_edge", "checkerboard", "impulse", "lcg_random",
    "esp32_snapshot_20261119"
};

static uint8_t input_frame[INPUT_BYTES] __attribute__((aligned(64)));
static uint8_t output_frame[OUTPUT_BYTES] __attribute__((aligned(64)));
static uint8_t golden_frame[OUTPUT_BYTES] __attribute__((aligned(64)));

static void generate_pattern(unsigned pattern)
{
    uint32_t state = 20261119U;
    unsigned y, x;

    for (y = 0; y < IMAGE_HEIGHT; ++y) {
        for (x = 0; x < IMAGE_WIDTH; ++x) {
            uint8_t value = 0U;
            switch (pattern) {
            case 0:
                value = (uint8_t)((x * 255U) / (IMAGE_WIDTH - 1U));
                break;
            case 1:
                value = (uint8_t)((y * 255U) / (IMAGE_HEIGHT - 1U));
                break;
            case 2:
                value = (x < IMAGE_WIDTH / 2U) ? 0U : 255U;
                break;
            case 3:
                value = (y < IMAGE_HEIGHT / 2U) ? 0U : 255U;
                break;
            case 4:
                value = ((x * IMAGE_HEIGHT) >= (y * IMAGE_WIDTH)) ? 255U : 0U;
                break;
            case 5:
                value = (((x / 4U + y / 4U) & 1U) != 0U) ? 255U : 0U;
                break;
            case 6:
                value = ((x == IMAGE_WIDTH / 2U) && (y == IMAGE_HEIGHT / 2U)) ? 255U : 0U;
                break;
            case 7:
                state = state * 1664525U + 1013904223U;
                value = (uint8_t)(state >> 24);
                break;
            default:
                value = camera_frame_data[y * IMAGE_WIDTH + x];
                break;
            }
            input_frame[y * IMAGE_WIDTH + x] = value;
        }
    }
}

static void compute_golden(void)
{
    unsigned y, x, k, ky, kx;
    for (y = 0; y < OUTPUT_HEIGHT; ++y) {
        for (x = 0; x < OUTPUT_WIDTH; ++x) {
            const unsigned pixel = y * OUTPUT_WIDTH + x;
            for (k = 0; k < FILTER_COUNT; ++k) {
                int32_t accum = 0;
                int32_t scaled;
                uint32_t magnitude;
                uint8_t result;
                for (ky = 0; ky < 3U; ++ky) {
                    for (kx = 0; kx < 3U; ++kx) {
                        const unsigned source = (y + ky) * IMAGE_WIDTH + (x + kx);
                        const unsigned wi = ky * 3U + kx;
                        accum += (int32_t)filter_weights[k][wi] * (int32_t)input_frame[source];
                    }
                }
                scaled = (accum + (1 << (SHIFT_AMOUNT - 1U))) >> SHIFT_AMOUNT;
                magnitude = (scaled < 0) ? (uint32_t)(-scaled) : (uint32_t)scaled;
                if (POST_MODE_ABS != 0U) {
                    result = (magnitude > 255U) ? 255U : (uint8_t)magnitude;
                } else if (scaled <= 0) {
                    result = 0U;
                } else {
                    result = (scaled > 255) ? 255U : (uint8_t)scaled;
                }
                golden_frame[pixel * FILTER_COUNT + k] = result;
            }
        }
    }
}

static int configure_conv(void)
{
    unsigned k, i;
    for (k = 0; k < FILTER_COUNT; ++k) {
        for (i = 0; i < FILTER_SIZE; ++i) {
            const uint32_t reg = CONV_WEIGHT_BASE + ((k * FILTER_SIZE + i) * 4U);
            Xil_Out32((UINTPTR)(CONV_BASE + reg), (uint32_t)(uint8_t)filter_weights[k][i]);
        }
        Xil_Out32((UINTPTR)(CONV_BASE + CONV_BIAS_BASE + (k * 4U)), 0U);
    }
    Xil_Out32((UINTPTR)(CONV_BASE + CONV_CONTROL), SHIFT_AMOUNT | (POST_MODE_ABS << 8));

    for (k = 0; k < FILTER_COUNT; ++k) {
        for (i = 0; i < FILTER_SIZE; ++i) {
            const uint32_t reg = CONV_WEIGHT_BASE + ((k * FILTER_SIZE + i) * 4U);
            if ((Xil_In32((UINTPTR)(CONV_BASE + reg)) & 0xFFU) !=
                (uint32_t)(uint8_t)filter_weights[k][i]) {
                xil_printf("ERROR: Conv weight readback failed at filter %u index %u\r\n", k, i);
                return -1;
            }
        }
    }
    if (Xil_In32((UINTPTR)(CONV_BASE + CONV_CONTROL)) !=
        (SHIFT_AMOUNT | (POST_MODE_ABS << 8))) {
        xil_printf("ERROR: Conv control readback failed\r\n");
        return -1;
    }
    return 0;
}

static int wait_dma_idle(uint32_t timeout)
{
    while (timeout-- != 0U) {
        const uint32_t mm2s = Xil_In32((UINTPTR)(DMA_BASE + DMA_MM2S_DMASR));
        const uint32_t s2mm = Xil_In32((UINTPTR)(DMA_BASE + DMA_S2MM_DMASR));
        if (((mm2s | s2mm) & 0x00000070U) != 0U) {
            xil_printf("ERROR: AXI DMA status MM2S=%08x S2MM=%08x\r\n", mm2s, s2mm);
            return -1;
        }
        if (((mm2s & 0x2U) != 0U) && ((s2mm & 0x2U) != 0U))
            return 0;
    }
    xil_printf("ERROR: AXI DMA timeout MM2S=%08x S2MM=%08x\r\n",
               Xil_In32((UINTPTR)(DMA_BASE + DMA_MM2S_DMASR)),
               Xil_In32((UINTPTR)(DMA_BASE + DMA_S2MM_DMASR)));
    return -1;
}

static int run_dma_frame(uint64_t *elapsed_ticks)
{
    XTime start, end;
    uint32_t output_address = (uint32_t)(UINTPTR)output_frame;
    uint32_t input_address = (uint32_t)(UINTPTR)input_frame;

    Xil_DCacheFlushRange((UINTPTR)input_frame, INPUT_BYTES);
    Xil_DCacheFlushRange((UINTPTR)output_frame, OUTPUT_BYTES);

    Xil_Out32((UINTPTR)(DMA_BASE + DMA_MM2S_DMASR), 0x00007000U);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_S2MM_DMASR), 0x00007000U);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_S2MM_DMACR), 0x00000001U);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_S2MM_DA), output_address);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_S2MM_DA_MSB), 0U);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_S2MM_LENGTH), OUTPUT_BYTES);

    XTime_GetTime(&start);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_MM2S_DMACR), 0x00000001U);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_MM2S_SA), input_address);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_MM2S_SA_MSB), 0U);
    Xil_Out32((UINTPTR)(DMA_BASE + DMA_MM2S_LENGTH), INPUT_BYTES);
    if (wait_dma_idle(100000000U) != 0)
        return -1;
    XTime_GetTime(&end);
    *elapsed_ticks = (uint64_t)(end - start);

    Xil_DCacheInvalidateRange((UINTPTR)output_frame, OUTPUT_BYTES);
    return 0;
}

static uint32_t compare_output(void)
{
    unsigned i;
    uint32_t mismatches = 0U;
    for (i = 0; i < OUTPUT_BYTES; ++i) {
        if (output_frame[i] != golden_frame[i]) {
            if (mismatches < 8U)
                xil_printf("mismatch byte %u: PL=%02x ARM=%02x\r\n",
                           i, output_frame[i], golden_frame[i]);
            ++mismatches;
        }
    }
    return mismatches;
}

int main(void)
{
    unsigned test;
    xil_printf("TTCS2 B3 bare-metal static-frame test\r\n");
    xil_printf("Conv base=%08x DMA base=%08x, image=%ux%u, K=4\r\n",
               (uint32_t)CONV_BASE, (uint32_t)DMA_BASE, IMAGE_WIDTH, IMAGE_HEIGHT);

    if (configure_conv() != 0)
        return -1;

    for (test = 0; test < (sizeof(pattern_names) / sizeof(pattern_names[0])); ++test) {
        uint64_t ticks = 0U;
        uint32_t mismatches;
        generate_pattern(test);
        compute_golden();
        if (run_dma_frame(&ticks) != 0)
            return -2;
        mismatches = compare_output();
        xil_printf("%s: %u output pixels, %u channel bytes, mismatches=%u, DMA/PL timer ticks=0x%08x%08x\r\n",
                   pattern_names[test], OUTPUT_PIXELS, OUTPUT_BYTES, mismatches,
                   (uint32_t)(ticks >> 32), (uint32_t)ticks);
        if (mismatches != 0U)
            return -3;
    }

    if (Xil_In32((UINTPTR)(CONV_BASE + CONV_STATUS)) != 0U) {
        xil_printf("ERROR: Conv status register is nonzero: %08x\r\n",
                   Xil_In32((UINTPTR)(CONV_BASE + CONV_STATUS)));
        return -4;
    }
    xil_printf("B3 PASS: all static frames match the ARM golden model bit-for-bit.\r\n");
    return 0;
}
