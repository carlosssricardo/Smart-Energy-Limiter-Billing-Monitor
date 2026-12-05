/*
 * Smart Energy Limiter & Billing Monitor - Zybo Z7-10 (PS + PL)
 *
 * Program bare-metal ARM yang membaca IP energy_monitor_axi lewat AXI dan
 * menampilkan dashboard di Serial Terminal (115200 8N1), diperbarui tiap 1 detik.
 *
 * Perintah keyboard:
 *   1 / 2 / 3 : kapasitas MCB dari PS = 900 / 1300 / 2200 W
 *   0         : kapasitas MCB kembali dari tombol board (BTN1)
 *   r         : reset sistem (sama dengan BTN0)
 */
#include "xil_printf.h"
#include "xparameters.h"
#include "xuartps_hw.h"
#include "sleep.h"
#include "energy_monitor.h"

#define UART_BASE           STDIN_BASEADDRESS

/* Tarif listrik PLN (Rp/kWh) x 100 -> Rp 1.444,70 */
#define TARIF_RP_X100       144470ULL

/* 1 = bersihkan layar tiap update (dashboard diam di tempat).
 * Set 0 jika terminal tidak mendukung kode ANSI (layar akan menggulir). */
#define USE_ANSI_CLEAR      1

#define LOG_SHOWN           5U

#define LINE_EQ  "=============================================================\r\n"
#define LINE_MIN "-------------------------------------------------------------\r\n"

static const char *status_text[4] = {
    "AMAN (IDLE_NORMAL)",
    "PERINGATAN (WARNING_STATE)",
    "MASA TENGGANG (GRACE_PERIOD)",
    "PEMUTUSAN OTOMATIS (AUTO_SHEDDING)"
};

static int uart_getc_nb(void)
{
    if (XUartPs_IsReceiveData(UART_BASE))
        return (int)XUartPs_RecvByte(UART_BASE);
    return -1;
}

static u32 read_log(u32 addr)
{
    em_write(EM_BRAM_ADDR, addr & 0x1FU);
    (void)em_read(EM_ID);               /* beri waktu BRAM baca sinkron */
    return em_read(EM_BRAM_DATA);
}

static void print_sw_bits(u32 sw)
{
    for (int b = 3; b >= 0; b--)
        xil_printf("%c", (sw >> b) & 1U ? '1' : '0');
}

static void draw_dashboard(void)
{
    u32 st    = em_read(EM_STATUS);
    u32 p     = em_read(EM_P_SUPPLIED);
    u32 mcb   = em_read(EM_MCB_ACTIVE);
    u32 e_ws  = em_read(EM_ENERGY_WS);
    u32 ctrl  = em_read(EM_CTRL);
    u32 trips = EM_STATUS_TRIPS(st);

    /* kWh x 1e6 = Ws / 3.6 ; tagihan (Rp x 100) = Ws * tarif_x100 / 3.6e6 */
    u64 kwh_u   = ((u64)e_ws * 10ULL) / 36ULL;
    u64 rp_x100 = ((u64)e_ws * TARIF_RP_X100) / 3600000ULL;

#if USE_ANSI_CLEAR
    xil_printf("\x1b[2J\x1b[H");
#else
    xil_printf("\r\n");
#endif
    xil_printf(LINE_EQ);
    xil_printf("   SMART ENERGY LIMITER & BILLING MONITOR (ZYBO Z7-10)\r\n");
    xil_printf(LINE_EQ);
    xil_printf(" Uptime Sistem       :  %5u detik\r\n", (unsigned)EM_STATUS_UPTIME(st));
    xil_printf(" Kapasitas MCB       :  %5u W  [1:900W | 2:1300W | 3:2200W | 0:HW]%s\r\n",
               (unsigned)mcb, (ctrl & EM_CTRL_OVERRIDE) ? " (PS)" : "");
    xil_printf(" Daya Tersuplai      :  %5u W\r\n", (unsigned)p);
    xil_printf(" Status Proteksi     : %s\r\n", status_text[EM_STATUS_STATE(st)]);
    xil_printf(" Akumulasi Energi    : %u Ws (%u.%06u kWh)\r\n", (unsigned)e_ws,
               (unsigned)(kwh_u / 1000000ULL), (unsigned)(kwh_u % 1000000ULL));
    xil_printf(" Estimasi Tagihan    : Rp %u,%02u\r\n",
               (unsigned)(rp_x100 / 100ULL), (unsigned)(rp_x100 % 100ULL));
    xil_printf(" Total Kejadian Trip : %u kali\r\n", (unsigned)trips);
    xil_printf(LINE_MIN);
    xil_printf(" RIWAYAT LOG OVERLOAD (BRAM - %u TERAKHIR):\r\n", LOG_SHOWN);

    if (trips == 0U) {
        xil_printf("  (Belum ada kejadian overload tercatat di BRAM)\r\n");
    } else {
        u32 n = trips < LOG_SHOWN ? trips : LOG_SHOWN;
        for (u32 i = 0; i < n; i++) {
            u32 idx = trips - 1U - i;          /* entri terbaru lebih dulu */
            u32 d   = read_log(idx);
            xil_printf("  #%-2u t=%4u s | Puncak %4u W | SW=", (unsigned)(idx + 1U),
                       (unsigned)EM_LOG_TIME(d), (unsigned)EM_LOG_PEAK(d));
            print_sw_bits(EM_LOG_SW(d));
            xil_printf("\r\n");
        }
    }
    xil_printf(LINE_EQ);
    xil_printf(" Perintah: 1/2/3 = set MCB | 0 = MCB dari board | r = reset\r\n");
}

static void set_mcb(u32 watt)
{
    em_write(EM_MCB_VAL, watt);
    em_write(EM_CTRL, EM_CTRL_OVERRIDE);
}

int main(void)
{
    u32 tick = 0;

    u32 id = em_read(EM_ID);
    if (id != EM_ID_VALUE) {
        xil_printf("\r\nERROR: IP energy monitor tidak terdeteksi di 0x%08x (ID=0x%08x).\r\n"
                   "Pastikan bitstream sudah ter-program.\r\n",
                   (unsigned)EM_BASEADDR, (unsigned)id);
        return -1;
    }

    draw_dashboard();

    for (;;) {
        int refresh = 1;
        switch (uart_getc_nb()) {
        case '1': set_mcb(900);  break;
        case '2': set_mcb(1300); break;
        case '3': set_mcb(2200); break;
        case '0':
        case 'h': em_write(EM_CTRL, 0); break;
        case 'r': em_write(EM_CTRL, em_read(EM_CTRL) | EM_CTRL_SOFT_RST); break;
        default:  refresh = 0; break;
        }

        usleep(10000);
        if (++tick >= 100U || refresh) {      /* tiap ~1 detik atau setelah perintah */
            tick = 0;
            draw_dashboard();
        }
    }
    return 0;
}
