#ifndef ENERGY_MONITOR_H
#define ENERGY_MONITOR_H

#include "xil_io.h"
#include "xil_types.h"

/* Base address AXI di block design (diset di build_hw.tcl) */
#define EM_BASEADDR        0x43C00000U

/* Offset register (lihat energy_monitor_axi.vhd) */
#define EM_CTRL            0x00U  /* RW bit0 override, bit1 soft reset   */
#define EM_MCB_VAL         0x04U  /* RW batas MCB dari PS (W)            */
#define EM_BRAM_ADDR       0x08U  /* RW alamat trip log (0..31)          */
#define EM_P_SUPPLIED      0x0CU  /* RO daya tersuplai (W)               */
#define EM_MCB_ACTIVE      0x10U  /* RO batas MCB aktif (W)              */
#define EM_ENERGY_WS       0x14U  /* RO energi (Watt-detik)              */
#define EM_STATUS          0x18U  /* RO uptime|trip_count|state          */
#define EM_BRAM_DATA       0x1CU  /* RO isi trip log                     */
#define EM_IO              0x20U  /* RO sw|relay|rgb|btn                 */
#define EM_ID              0x24U  /* RO 0xE11E0001                       */

#define EM_ID_VALUE        0xE11E0001U
#define EM_CTRL_OVERRIDE   (1U << 0)
#define EM_CTRL_SOFT_RST   (1U << 1)

static inline u32  em_read(u32 off)          { return Xil_In32(EM_BASEADDR + off); }
static inline void em_write(u32 off, u32 v)  { Xil_Out32(EM_BASEADDR + off, v); }

/* Field STATUS */
#define EM_STATUS_STATE(s)      ((s) & 0x3U)
#define EM_STATUS_TRIPS(s)      (((s) >> 4) & 0x3FU)
#define EM_STATUS_UPTIME(s)     (((s) >> 16) & 0xFFFFU)

/* Field BRAM_DATA (trip log) */
#define EM_LOG_PEAK(d)          (((d) >> 16) & 0xFFFFU)
#define EM_LOG_TIME(d)          (((d) >> 4) & 0xFFFU)
#define EM_LOG_SW(d)            ((d) & 0xFU)

/* Field IO */
#define EM_IO_SW(v)             ((v) & 0xFU)
#define EM_IO_RELAY(v)          (((v) >> 4) & 0xFU)
#define EM_IO_RGB(v)            (((v) >> 8) & 0x7U)
#define EM_IO_BTN(v)            (((v) >> 12) & 0xFU)

#endif
