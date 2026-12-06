/*
 * Smart Energy Limiter & Billing Monitor - Zybo Z7-10 (PS + PL)
 *
 * Dashboard berwarna di Serial Terminal (115200 8N1, lebar minimal 100 kolom).
 * Data dibaca dari IP energy_monitor_axi lewat AXI4-Lite (lihat energy_monitor.h).
 *
 * Perintah keyboard:
 *   1 / 2 / 3 : kapasitas MCB dari PC = 900 / 1300 / 2200 W
 *   0         : kapasitas MCB kembali dari tombol board (BTN1)
 *   r         : reset sistem (sama dengan BTN0)
 *   u         : ganti garis bingkai VT100 <-> ASCII (jika garis tampil sebagai huruf)
 *   c         : warna ON / OFF
 */
#include <stdio.h>
#include <string.h>
#include "xil_printf.h"
#include "xparameters.h"
#include "xuartps_hw.h"
#include "sleep.h"
#include "energy_monitor.h"

#define UART_BASE       STDIN_BASEADDRESS

/* Tarif listrik PLN R-1 (Rp/kWh) x 100 -> Rp 1.444,70 */
#define TARIF_RP_X100   144470ULL

/* Tata letak (kolom terminal, dimulai dari 1) */
#define W               100     /* kolom border kanan            */
#define COL_MID         51      /* kolom pemisah panel kiri/kanan */
#define COL_L           3       /* awal isi panel kiri            */
#define COL_R           53      /* awal isi panel kanan           */
#define COL_RV          70      /* kolom nilai panel kanan        */
#define BAR_W           50      /* lebar bar beban                */
#define SPARK_N         46      /* jumlah sampel grafik daya      */
#define EVT_N           4       /* jumlah log kejadian            */
#define TRIP_SHOWN      4       /* jumlah riwayat trip            */

/* Kode warna ANSI */
#define C_BORDER  "36"
#define C_DIM     "90"
#define C_BOLD    "1"
#define C_GREEN   "32"
#define C_YELLOW  "33"
#define C_RED     "31"
#define C_CYAN    "96"
#define C_WHITE   "97;1"

/* ------------------------------------------------------------------ glyph
 * Semua simbol 1 byte. Karakter Unicode (2-3 byte) bisa terpotong di Serial
 * Monitor Vitis dan tampil sebagai "?". Garis bingkai memakai mode line-drawing
 * VT100 (ESC ( 0): huruf q/x/l/k/... ditampilkan terminal sebagai garis.
 */
#define DEC_ON   "\x1b(0"
#define DEC_OFF  "\x1b(B"

typedef struct {
    int dec;                                   /* 1 = pakai line drawing VT100 */
    const char *tl, *tr, *bl, *br, *h, *v, *lt, *rt, *tt, *bt, *x;
    const char *empty, *on, *off, *cut, *ok;
    const char *spark[8];
} glyphs_t;

static const glyphs_t G_LINE = {
    1, "l", "k", "m", "j", "q", "x", "t", "u", "w", "v", "n",
    DEC_ON "a" DEC_OFF, DEC_ON "`" DEC_OFF, DEC_ON "~" DEC_OFF, "X", DEC_ON "`" DEC_OFF,
    { "_", ".", ":", "-", "=", "+", "*", "#" }
};
static const glyphs_t G_ASC = {
    0, "+", "+", "+", "+", "=", "|", "+", "+", "+", "+", "+",
    ".", "*", "-", "X", "*",
    { "_", ".", ":", "-", "=", "+", "*", "#" }
};

static const glyphs_t *g = &G_LINE;
static int use_color = 1;

/* ------------------------------------------------------------------ data */
static const char *dev_name[4]  = { "Lampu & Kipas", "Laptop / PC", "Rice Cooker", "Water Heater" };
static const u32   dev_watt[4]  = { 100, 300, 450, 900 };

typedef struct {
    u32 uptime, state, trips, p, mcb, ews, override, sw, relay, demand;
} snap_t;

typedef struct { u32 t; const char *col; char msg[37]; } event_t;   /* maks 36 karakter */

static u32     spark[SPARK_N];
static event_t events[EVT_N];
static u32     evt_count;
static u32     peak_w;
static u32     grace_entry;
static int     blink;

/* ------------------------------------------------------------------ output helpers */
static void at(int col)              { xil_printf("\x1b[%dG", col); }
static void color(const char *c)     { if (use_color) xil_printf("\x1b[%sm", c); }
static void nocolor(void)            { if (use_color) xil_printf("\x1b[0m"); }
static void put(const char *s)       { xil_printf("%s", s); }
static void rep(const char *s, int n){ while (n-- > 0) put(s); }
static void pct_sign(void)           { xil_printf("%c", '%'); }

static void hms(char *buf, u32 s)
{
    snprintf(buf, 16, "%02u:%02u:%02u", (unsigned)((s / 3600U) % 100U),
             (unsigned)((s / 60U) % 60U), (unsigned)(s % 60U));
}

static void thousands(char *out, u64 v)
{
    char tmp[28];
    int n = 0, k = 0;
    do {
        if (k && (k % 3) == 0) tmp[n++] = '.';
        tmp[n++] = (char)('0' + (v % 10U));
        v /= 10U;
        k++;
    } while (v);
    for (int i = 0; i < n; i++) out[i] = tmp[n - 1 - i];
    out[n] = '\0';
}

static const char *load_color(u32 v, u32 mcb)
{
    u32 warn = (mcb * 13U) / 16U;              /* sama dengan power_decoder.vhd */
    if (v > mcb)   return C_RED;
    if (v >= warn) return C_YELLOW;
    return C_GREEN;
}

/* Perkiraan beban yang diputus FSM (logika sama dengan power_protection_fsm.vhd) */
static const char *shed_text(u32 sw, u32 peak, u32 mcb)
{
    if ((sw & 8U) && peak > 900U && (peak - 900U) > mcb) return "SW3+SW2";
    if (sw & 8U) return "SW3";
    if (sw & 4U) return "SW2";
    return "SW1";
}

/* --- baris & garis bingkai --- */
static void bdr_on(void)  { color(C_BORDER); if (g->dec) put(DEC_ON); }
static void bdr_off(void) { if (g->dec) put(DEC_OFF); nocolor(); }

/* Judul di dalam garis, mis. "+= PERANGKAT ====" */
static int rule_label(const char *txt)
{
    bdr_off();
    color(C_WHITE); xil_printf(" %s ", txt); nocolor();
    bdr_on();
    return (int)strlen(txt) + 2;
}

static void hrule(const char *l, const char *mid, const char *r, int split,
                  const char *lab_l, const char *lab_r)
{
    int c = 2;                                 /* kolom berikutnya yang dicetak */
    put("\x1b[2K");
    bdr_on();
    put(l);
    while (c < W) {
        if (split && c == COL_MID) {
            put(mid); c++;
            if (lab_r) { put(g->h); c++; c += rule_label(lab_r); }
            continue;
        }
        if (c == 3 && lab_l) { c += rule_label(lab_l); continue; }
        put(g->h); c++;
    }
    put(r);
    bdr_off();
    put("\r\n");
}

static void row_open(void)  { put("\x1b[2K"); bdr_on(); put(g->v); bdr_off(); put(" "); }
static void row_mid(void)   { at(COL_MID); bdr_on(); put(g->v); bdr_off(); put(" "); }
static void row_close(void) { at(W); bdr_on(); put(g->v); bdr_off(); put("\r\n"); }

/* ------------------------------------------------------------------ events */
static void add_event(u32 t, const char *col, const char *msg)
{
    event_t *e = &events[evt_count % EVT_N];
    e->t = t;
    e->col = col;
    strncpy(e->msg, msg, sizeof(e->msg) - 1);
    e->msg[sizeof(e->msg) - 1] = '\0';
    evt_count++;
}

/* ------------------------------------------------------------------ register */
static void read_snap(snap_t *s)
{
    u32 st = em_read(EM_STATUS);
    u32 io = em_read(EM_IO);

    s->uptime   = EM_STATUS_UPTIME(st);
    s->state    = EM_STATUS_STATE(st);
    s->trips    = EM_STATUS_TRIPS(st);
    s->p        = em_read(EM_P_SUPPLIED);
    s->mcb      = em_read(EM_MCB_ACTIVE);
    s->ews      = em_read(EM_ENERGY_WS);
    s->override = em_read(EM_CTRL) & EM_CTRL_OVERRIDE;
    s->sw       = EM_IO_SW(io);
    s->relay    = EM_IO_RELAY(io);
    s->demand   = 0;
    for (int i = 0; i < 4; i++)
        if (s->sw & (1U << i)) s->demand += dev_watt[i];
}

static u32 read_log(u32 addr)
{
    em_write(EM_BRAM_ADDR, addr & 0x1FU);
    (void)em_read(EM_ID);                      /* beri waktu BRAM baca sinkron */
    return em_read(EM_BRAM_DATA);
}

/* Deteksi perubahan untuk log kejadian & grafik */
static void track(const snap_t *s, const snap_t *prev, int first)
{
    char msg[48];

    if (first) {
        add_event(s->uptime, C_CYAN, "Dashboard aktif, IP terdeteksi");
        peak_w = s->demand;
        grace_entry = s->uptime;
        return;
    }

    if (s->uptime < prev->uptime) {            /* counter kembali ke 0 -> reset */
        memset(spark, 0, sizeof(spark));
        peak_w = 0;
        add_event(s->uptime, C_CYAN, "Sistem di-reset (BTN0 / [r])");
    } else {
        /* satu sampel grafik per detik FPGA */
        for (u32 t = prev->uptime; t < s->uptime; t++) {
            memmove(&spark[0], &spark[1], (SPARK_N - 1) * sizeof(u32));
            spark[SPARK_N - 1] = s->p;
        }
    }

    if (s->demand > peak_w) peak_w = s->demand;

    if (s->mcb != prev->mcb) {
        snprintf(msg, sizeof(msg), "MCB -> %u W (%s)", (unsigned)s->mcb,
                 s->override ? "perintah PC" : "BTN1 board");
        add_event(s->uptime, C_CYAN, msg);
    }

    if (s->state != prev->state) {
        switch (s->state) {
        case 0:
            add_event(s->uptime, C_GREEN, "Kembali normal (AMAN)");
            break;
        case 1:
            add_event(s->uptime, C_YELLOW, "Beban > 81% MCB - PERINGATAN");
            break;
        case 2:
            grace_entry = s->uptime;
            snprintf(msg, sizeof(msg), "OVERLOAD %u W > MCB %u W",
                     (unsigned)s->demand, (unsigned)s->mcb);
            add_event(s->uptime, C_RED, msg);
            break;
        default:
            snprintf(msg, sizeof(msg), "TRIP! %s diputus otomatis",
                     shed_text(s->sw, s->demand, s->mcb));
            add_event(s->uptime, C_RED, msg);
            put("\a");                         /* bunyi beep di terminal */
            break;
        }
    }
}

/* ------------------------------------------------------------------ gambar */
static void draw_banner(const snap_t *s)
{
    char txt[128];
    const char *col;
    u32 pct = s->mcb ? (s->demand * 100U) / s->mcb : 0;

    switch (s->state) {
    case 0:
        col = "30;42";
        snprintf(txt, sizeof(txt), " AMAN  |  Beban %u W = %u%% dari MCB %u W  -  semua perangkat tersuplai normal",
                 (unsigned)s->demand, (unsigned)pct, (unsigned)s->mcb);
        break;
    case 1:
        col = "30;43";
        snprintf(txt, sizeof(txt), " PERINGATAN  |  Beban %u W = %u%% dari MCB %u W  -  kurangi pemakaian sebelum overload",
                 (unsigned)s->demand, (unsigned)pct, (unsigned)s->mcb);
        break;
    case 2: {
        u32 el  = s->uptime - grace_entry;
        u32 rem = (el < 3U) ? (3U - el) : 1U;
        col = blink ? "97;41;1" : "31;1";
        snprintf(txt, sizeof(txt), " >> OVERLOAD <<  |  %u W melebihi MCB %u W  -  pemutusan otomatis dalam %u detik!",
                 (unsigned)s->demand, (unsigned)s->mcb, (unsigned)rem);
        break;
    }
    default:
        col = "97;41;1";
        snprintf(txt, sizeof(txt), " AUTO-SHEDDING  |  %s diputus  -  matikan beban berlebih lalu tekan BTN0 / [r]",
                 shed_text(s->sw, peak_w, s->mcb));
        break;
    }

    int pad = (W - 3) - (int)strlen(txt);
    row_open();
    color(col);
    put(txt);
    rep(" ", pad);
    nocolor();
    row_close();
}

static void draw_bar(const snap_t *s)
{
    u32 fill = s->mcb ? (s->demand * BAR_W) / s->mcb : 0;
    u32 pct  = s->mcb ? (s->demand * 100U) / s->mcb : 0;
    if (fill > BAR_W) fill = BAR_W;

    row_open();
    color(C_BOLD); put("Beban "); nocolor();
    put("[");
    if (use_color) {                           /* blok = spasi berwarna latar */
        const char *fg = load_color(s->demand, s->mcb);
        xil_printf("\x1b[%sm", !strcmp(fg, C_RED) ? "41" : (!strcmp(fg, C_YELLOW) ? "43" : "42"));
        rep(" ", (int)fill);
        nocolor();
    } else {
        rep("#", (int)fill);
    }
    color(C_DIM); rep(g->empty, BAR_W - (int)fill); nocolor();
    put("]");
    color(load_color(s->demand, s->mcb));
    xil_printf("  %4u / %4u W  %3u", (unsigned)s->demand, (unsigned)s->mcb, (unsigned)pct);
    pct_sign();
    if (s->demand > s->mcb) put("  OVERLOAD");
    nocolor();
    row_close();
}

static void draw_device(int i, const snap_t *s)
{
    u32 on  = (s->sw >> i) & 1U;
    u32 sup = (s->relay >> i) & 1U;

    at(COL_L);
    color(C_DIM); xil_printf("SW%d", i); nocolor();
    at(COL_L + 5);  put(dev_name[i]);
    at(COL_L + 21); xil_printf("%4u W", (unsigned)dev_watt[i]);
    at(COL_L + 30);
    if (!on)       { color(C_DIM);   put(g->off); put(" OFF"); }
    else if (sup)  { color(C_GREEN); put(g->on);  put(" ON");  }
    else           { color(C_RED);   put(g->cut); put(" DIPUTUS"); }
    nocolor();
}

static void draw_spark(const snap_t *s)
{
    u32 max = s->mcb;
    for (int i = 0; i < SPARK_N; i++) if (spark[i] > max) max = spark[i];
    if (max == 0) max = 1;

    at(COL_L);
    for (int i = 0; i < SPARK_N; i++) {
        u32 v = spark[i];
        if (v == 0) { color(C_DIM); put(g->spark[0]); nocolor(); continue; }
        u32 lvl = (v * 7U + max - 1U) / max;
        if (lvl < 1U) lvl = 1U;
        if (lvl > 7U) lvl = 7U;
        color(load_color(v, s->mcb));
        put(g->spark[lvl]);
        nocolor();
    }
}

static void right_label(const char *label)
{
    at(COL_R); color(C_DIM); put(label); nocolor(); at(COL_RV);
}

static void draw_right(int r, const snap_t *s)
{
    char a[32], b[32];
    u64 kwh_u, rp_x100;
    u32 avg = s->uptime ? s->ews / s->uptime : 0;

    switch (r) {
    case 0:
        right_label("Uptime");
        hms(a, s->uptime); color(C_WHITE); put(a); nocolor();
        break;
    case 1:
        right_label("Kapasitas MCB");
        color(C_WHITE); xil_printf("%u W", (unsigned)s->mcb); nocolor();
        color(C_DIM); put(s->override ? "  (diatur PC)" : "  (tombol BTN1)"); nocolor();
        break;
    case 2:
        right_label("Daya tersuplai");
        color(load_color(s->p, s->mcb)); xil_printf("%u W", (unsigned)s->p); nocolor();
        break;
    case 3:
        right_label("Puncak / rata2");
        xil_printf("%u W / %u W", (unsigned)peak_w, (unsigned)avg);
        break;
    case 4:
        right_label("Energi");
        kwh_u = ((u64)s->ews * 10ULL) / 36ULL;       /* kWh x 1e6 */
        color(C_WHITE);
        xil_printf("%u.%06u kWh", (unsigned)(kwh_u / 1000000ULL), (unsigned)(kwh_u % 1000000ULL));
        nocolor();
        color(C_DIM); xil_printf("  (%u Ws)", (unsigned)s->ews); nocolor();
        break;
    case 5:
        right_label("Tagihan saat ini");
        rp_x100 = ((u64)s->ews * TARIF_RP_X100) / 3600000ULL;
        thousands(a, rp_x100 / 100ULL);
        color(C_YELLOW); color(C_BOLD);
        xil_printf("Rp %s,%02u", a, (unsigned)(rp_x100 % 100ULL));
        nocolor();
        break;
    default:
        right_label("Proyeksi / bulan");
        /* rata-rata W x 24 jam x 30 hari / 1000 -> kWh, x tarif */
        rp_x100 = ((u64)avg * 720ULL * TARIF_RP_X100) / 1000ULL;
        thousands(b, rp_x100 / 100ULL);
        xil_printf("Rp %s", b);
        color(C_DIM); put("  @Rp1.444,70/kWh"); nocolor();
        break;
    }
}

static void draw_trip_row(int r, const snap_t *s)
{
    at(COL_L);
    if (s->trips == 0U) {
        if (r == 0) { color(C_GREEN); put(g->ok); put(" Belum ada kejadian overload di BRAM"); nocolor(); }
        return;
    }
    if ((u32)r >= s->trips || r >= TRIP_SHOWN) return;

    u32 idx = s->trips - 1U - (u32)r;                /* terbaru lebih dulu */
    u32 d   = read_log(idx);
    u32 sw  = EM_LOG_SW(d);
    char t[16];
    hms(t, EM_LOG_TIME(d));

    color(C_RED); xil_printf("#%u", (unsigned)(idx + 1U)); nocolor();
    xil_printf(" %s  ", t);
    color(C_BOLD); xil_printf("%4u W", (unsigned)EM_LOG_PEAK(d)); nocolor();
    color(C_DIM);
    xil_printf("  SW=%c%c%c%c ", (sw & 8U) ? '1' : '0', (sw & 4U) ? '1' : '0',
               (sw & 2U) ? '1' : '0', (sw & 1U) ? '1' : '0');
    nocolor();
    xil_printf("-> %s", shed_text(sw, EM_LOG_PEAK(d), s->mcb));
}

static void draw_event_row(int r)
{
    if ((u32)r >= evt_count || r >= EVT_N) return;
    const event_t *e = &events[(evt_count - 1U - (u32)r) % EVT_N];   /* terbaru di atas */
    char t[16];
    hms(t, e->t);
    at(COL_R);
    color(C_DIM); put(t); nocolor();
    put("  ");
    color(e->col); put(e->msg); nocolor();
}

static void key(const char *k, const char *label)
{
    color(C_CYAN); color(C_BOLD); xil_printf("[%s]", k); nocolor();
    xil_printf(" %s  ", label);
}

static void draw(const snap_t *s)
{
    put("\x1b[H");                                    /* kursor ke kiri-atas, tanpa clear */

    hrule(g->tl, g->h, g->tr, 1, "SMART ENERGY LIMITER & BILLING MONITOR", "Zybo Z7-10  |  ARM + FPGA");

    draw_banner(s);
    draw_bar(s);

    hrule(g->lt, g->tt, g->rt, 1, "PERANGKAT", "ENERGI & TAGIHAN");
    for (int r = 0; r < 7; r++) {
        row_open();
        if (r < 4) draw_device(r, s);
        else if (r == 5) { at(COL_L); color(C_DIM); put("Daya tersuplai 46 detik terakhir:"); nocolor(); }
        else if (r == 6) draw_spark(s);
        row_mid();
        draw_right(r, s);
        row_close();
    }

    hrule(g->lt, g->x, g->rt, 1, "RIWAYAT TRIP (BRAM)", "LOG KEJADIAN");
    for (int r = 0; r < 4; r++) {
        row_open();
        draw_trip_row(r, s);
        row_mid();
        draw_event_row(r);
        row_close();
    }

    hrule(g->lt, g->bt, g->rt, 1, NULL, NULL);
    row_open();
    key("1", "900W"); key("2", "1300W"); key("3", "2200W"); key("0", "MCB board"); key("r", "Reset");
    at(W - 30); key("u", "Garis/ASCII"); key("c", "Warna");
    row_close();
    hrule(g->bl, g->h, g->br, 0, NULL, NULL);
    put("\x1b[J");                                    /* hapus sisa di bawah */
}

/* ------------------------------------------------------------------ main */
static int uart_getc_nb(void)
{
    if (XUartPs_IsReceiveData(UART_BASE))
        return (int)XUartPs_RecvByte(UART_BASE);
    return -1;
}

static void set_mcb(u32 watt)
{
    em_write(EM_MCB_VAL, watt);
    em_write(EM_CTRL, EM_CTRL_OVERRIDE);
}

int main(void)
{
    snap_t cur, prev;
    u32 tick = 0;

    u32 id = em_read(EM_ID);
    if (id != EM_ID_VALUE) {
        xil_printf("\r\nERROR: IP energy monitor tidak terdeteksi di 0x%08x (ID=0x%08x).\r\n"
                   "Pastikan bitstream sudah ter-program.\r\n",
                   (unsigned)EM_BASEADDR, (unsigned)id);
        return -1;
    }

    put(DEC_OFF "\x1b[0m\x1b[2J\x1b[?25l");                           /* bersihkan layar, sembunyikan kursor */
    read_snap(&cur);
    track(&cur, &cur, 1);
    prev = cur;
    draw(&cur);                                        /* gambar pertama langsung */

    for (;;) {
        int force = 1;
        switch (uart_getc_nb()) {
        case '1': set_mcb(900);  break;
        case '2': set_mcb(1300); break;
        case '3': set_mcb(2200); break;
        case '0':
        case 'h': em_write(EM_CTRL, 0); break;
        case 'r': em_write(EM_CTRL, em_read(EM_CTRL) | EM_CTRL_SOFT_RST); break;
        case 'u': g = (g == &G_LINE) ? &G_ASC : &G_LINE; put(DEC_OFF "\x1b[2J"); break;
        case 'c': use_color = !use_color; put("\x1b[0m\x1b[2J"); break;
        default:  force = 0; break;
        }

        /* Refresh tiap ~1 detik (~0,5 detik saat masa tenggang agar banner berkedip) */
        usleep(10000);
        u32 period = (cur.state == 2U) ? 50U : 100U;     /* x 10 ms */
        if (force || ++tick >= period) {
            tick = 0;
            read_snap(&cur);
            track(&cur, &prev, 0);
            prev = cur;
            blink = !blink;
            draw(&cur);
        }
    }
    return 0;
}
