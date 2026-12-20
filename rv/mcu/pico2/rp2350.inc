/* SPDX-License-Identifier: GPL-3.0-only */
/*
   RP2350 registers and board constants for the Pico 2 W.
   Two identical copies: rv/mcu/pico2/rp2350.inc and arm/mcu/pico2/rp2350.inc.
   Change both together (cmp them). Use C-style comments only: '#' is
   not a comment mid-line on ARM.
   Values from the RP2350 datasheet / pico-sdk headers.
*/

/* --- atomic aliases of peripheral registers (not SIO) --- */

.equ REG_XOR       , 0x1000
.equ REG_SET       , 0x2000
.equ REG_CLR       , 0x3000

/* --- clock rates ---
   WANT_PLL 1 (default): clk_sys 150 MHz from PLL_SYS, clk_peri 48 MHz from
   PLL_USB. NOPLL=1 make all gives WANT_PLL 0: everything on the 12 MHz XOSC.
   Numeric, not YES / NO: on Arm this file comes before core/config.inc. */

.ifndef WANT_PLL
.equ WANT_PLL      , 1
.endif

.equ XOSC_HZ       , 12000000     /* crystal */

/* PLL: VCO = XOSC_HZ / REFDIV * FBDIV (750 - 1600 MHz), out = VCO / POSTDIV1 / POSTDIV2
   (pico-sdk defaults for the RP2350) */
.equ PLL_SYS_REFDIV   , 1
.equ PLL_SYS_FBDIV    , 125       /* VCO 1500 MHz */
.equ PLL_SYS_POSTDIV1 , 5
.equ PLL_SYS_POSTDIV2 , 2         /* 150 MHz */
.equ PLL_USB_REFDIV   , 1
.equ PLL_USB_FBDIV    , 120       /* VCO 1440 MHz */
.equ PLL_USB_POSTDIV1 , 6
.equ PLL_USB_POSTDIV2 , 5         /* 48 MHz */
.equ PLL_SYS_VCO_HZ   , XOSC_HZ / PLL_SYS_REFDIV * PLL_SYS_FBDIV
.equ PLL_USB_VCO_HZ   , XOSC_HZ / PLL_USB_REFDIV * PLL_USB_FBDIV
.equ PLL_SYS_HZ       , PLL_SYS_VCO_HZ / PLL_SYS_POSTDIV1 / PLL_SYS_POSTDIV2
.equ PLL_USB_HZ       , PLL_USB_VCO_HZ / PLL_USB_POSTDIV1 / PLL_USB_POSTDIV2
.if (PLL_SYS_VCO_HZ < 750000000) || (PLL_SYS_VCO_HZ > 1600000000) || (PLL_USB_VCO_HZ < 750000000) || (PLL_USB_VCO_HZ > 1600000000)
.error "PLL VCO out of range (750 - 1600 MHz)"
.endif

.if WANT_PLL
.equ CLK_SYS_HZ    , PLL_SYS_HZ   /* clk_sys <- PLL_SYS */
.equ CLK_PERI_HZ   , PLL_USB_HZ   /* clk_peri <- PLL_USB: UART independent of clk_sys */
.equ CLK_PERI_SRC  , 2            /* CLK_PERI_CTRL.AUXSRC: clksrc_pll_usb */
.else
.equ CLK_SYS_HZ    , XOSC_HZ      /* clk_sys = clk_ref = XOSC */
.equ CLK_PERI_HZ   , CLK_SYS_HZ
.equ CLK_PERI_SRC  , 0            /* CLK_PERI_CTRL.AUXSRC: clk_sys */
.endif

.equ BAUD          , 115200
.equ CLK_REF_HZ    , XOSC_HZ      /* clk_ref = XOSC, feeds the tick generators */
.equ TIMER_HZ      , 1000000      /* TIMER0 tick: 1 us */

/* --- XOSC --- */

.equ XOSC_BASE          , 0x40048000
.equ XOSC_CTRL          , 0x00
.equ XOSC_STATUS        , 0x04    /* STABLE bit 31 */
.equ XOSC_STARTUP       , 0x0c
.equ XOSC_FREQ_1_15MHZ  , 0xaa0
.equ XOSC_ENABLE        , 0xfab << 12
.equ XOSC_STARTUP_DELAY , ((XOSC_HZ / 1000 + 128) / 256) * 6

/* --- CLOCKS --- */

.equ CLOCKS_BASE        , 0x40010000
.equ CLK_REF_CTRL       , 0x30    /* SRC bits 1:0 */
.equ CLK_REF_DIV        , 0x34
.equ CLK_REF_SELECTED   , 0x38    /* one-hot by SRC */
.equ CLK_SYS_CTRL       , 0x3c    /* SRC bit 0: 0 = clk_ref, 1 = aux; AUXSRC bits 7:5 (0 = PLL_SYS) */
.equ CLK_SYS_DIV        , 0x40
.equ CLK_SYS_SELECTED   , 0x44
.equ CLK_PERI_CTRL      , 0x48    /* AUXSRC bits 7:5 (0 = clk_sys), ENABLE bit 11 */
.equ CLK_PERI_DIV       , 0x4c
.equ CLK_REF_SRC_XOSC   , 2
.equ CLK_SYS_AUXSRC     , 7 << 5
.equ CLK_PERI_AUXSRC    , 7 << 5
.equ CLK_PERI_ENABLE    , 1 << 11
.equ CLK_DIV_1          , 1 << 16 /* DIV.INT = 1 */

/* --- PLL_SYS / PLL_USB --- */

.equ PLL_SYS_BASE       , 0x40050000
.equ PLL_USB_BASE       , 0x40058000
.equ PLL_CS             , 0x0     /* REFDIV bits 5:0, LOCK bit 31 */
.equ PLL_PWR            , 0x4
.equ PLL_FBDIV_INT      , 0x8
.equ PLL_PRIM           , 0xc     /* POSTDIV1 bits 18:16, POSTDIV2 bits 14:12 */
.equ PLL_PWR_PD         , 1 << 0
.equ PLL_PWR_POSTDIVPD  , 1 << 3
.equ PLL_PWR_VCOPD      , 1 << 5

/* --- QMI (flash interface): M0_TIMING CLKDIV bits 7:0 = clk_sys / flash SCK --- */

.equ QMI_BASE           , 0x400d0000
.equ QMI_M0_TIMING      , 0x0c

/* --- RESETS --- */

.equ RESETS_BASE        , 0x40020000
.equ RESETS_RESET       , 0x00
.equ RESETS_RESET_DONE  , 0x08
.equ RESET_IO_BANK0     , 1 << 6
.equ RESET_PADS_BANK0   , 1 << 9
.equ RESET_PLL_SYS      , 1 << 14
.equ RESET_PLL_USB      , 1 << 15
.equ RESET_TIMER0       , 1 << 23
.equ RESET_UART0        , 1 << 26

/* --- IO_BANK0: GPIOn_CTRL at 4 + 8n, FUNCSEL bits 4:0 --- */

.equ IO_BANK0_BASE      , 0x40028000
.equ IO_GPIO0_CTRL      , 0x04
.equ IO_GPIO1_CTRL      , 0x0c
.equ FUNCSEL_UART       , 2       /* GP0 UART0 TX, GP1 UART0 RX */

/* --- PADS_BANK0: GPIOn at 4 + 4n --- */

.equ PADS_BANK0_BASE    , 0x40038000
.equ PADS_GPIO0         , 0x04
.equ PADS_GPIO1         , 0x08
.equ PAD_SCHMITT        , 1 << 1
.equ PAD_PUE            , 1 << 3  /* pull-up */
.equ PAD_DRIVE_4MA      , 1 << 4
.equ PAD_IE             , 1 << 6  /* input enable */
.equ PAD_ISO            , 1 << 8  /* isolated: set at reset, clear last */
.equ PAD_UART_TX        , PAD_ISO | PAD_IE | PAD_DRIVE_4MA | PAD_SCHMITT
.equ PAD_UART_RX        , PAD_UART_TX | PAD_PUE

/* --- PL011 UART0: console on GP0 (TX) / GP1 (RX) --- */

.equ UART0_BASE    , 0x40070000
.equ UART_DR       , 0x000        /* data; bits 8-11 are receive errors */
.equ UART_FR       , 0x018        /* flags */
.equ UART_IBRD     , 0x024
.equ UART_FBRD     , 0x028
.equ UART_LCR_H    , 0x02c        /* write after IBRD / FBRD to latch them */
.equ UART_CR       , 0x030
.equ UART_FR_RXFE  , 1 << 4       /* receive FIFO empty */
.equ UART_FR_TXFF  , 1 << 5       /* transmit FIFO full */
.equ UART_LCR_H_8N1, 0x70         /* WLEN 8 bits, FIFOs on */
.equ UART_CR_ON    , 0x301        /* UARTEN, TXE, RXE */
.equ UART_BAUDDIV  , (CLK_PERI_HZ * 8 / BAUD + 1) / 2   /* 64ths, rounded */
.equ UART_IBRD_VAL , UART_BAUDDIV >> 6
.equ UART_FBRD_VAL , UART_BAUDDIV & 63

/* --- TICKS: tick generators, clk_ref / CYCLES --- */

.equ TICKS_BASE          , 0x40108000
.equ TICKS_TIMER0_CTRL   , 0x18   /* ENABLE bit 0 */
.equ TICKS_TIMER0_CYCLES , 0x1c   /* clk_ref cycles per tick */
.equ TICKS_CYCLES_1US    , CLK_REF_HZ / TIMER_HZ

/* --- TIMER0: 64-bit microsecond counter --- */

.equ TIMER0_BASE    , 0x400b0000
.equ TIMER_TIMERAWH , 0x24        /* raw reads, no latching */
.equ TIMER_TIMERAWL , 0x28
.equ TIMER_DBGPAUSE , 0x2c        /* bits 1, 2: pause while core 0 / 1 is halted in debug */

/* --- SIO: RISC-V machine timer (Hazard3 only) --- */

.equ SIO_BASE       , 0xd0000000
.equ SIO_MTIME_CTRL , SIO_BASE + 0x1a4
.equ SIO_MTIME      , SIO_BASE + 0x1b0   /* low word; high word at +4 */
.equ SIO_MTIMECMP   , SIO_BASE + 0x1b8   /* low word; high word at +4 */
.equ MTIME_CTRL_EN        , 1 << 0
.equ MTIME_CTRL_FULLSPEED , 1 << 1      /* count clk_sys, not the RISCV tick */
.equ MTIME_CTRL_DBGPAUSE  , 3 << 2      /* pause while core 0 / 1 is halted in debug */
.equ MTIME_HZ       , CLK_SYS_HZ

/* --- SIO GPIO: offsets from SIO_BASE --- */

.equ SIO_GPIO_IN      , 0x004
.equ SIO_GPIO_OUT_SET , 0x018
.equ SIO_GPIO_OUT_CLR , 0x020
.equ SIO_GPIO_OE_SET  , 0x038
.equ SIO_GPIO_OE_CLR  , 0x040
.equ FUNCSEL_SIO      , 5
.equ PAD_SLEWFAST     , 1 << 0
.equ PAD_DRIVE_12MA   , 3 << 4

/* --- CYW43439 (Wi-Fi / BT) pins, Pico 2 W (words/cyw-spi.s) --- */

.equ WL_ON_PIN  , 23              /* WL_REG_ON: power / reset, low = chip off */
.equ WL_D_PIN   , 24              /* WL_D: gSPI data, half duplex, also IRQ */
.equ WL_CS_PIN  , 25              /* WL_CS: chip select, active low */
.equ WL_CLK_PIN , 29              /* WL_CLK: gSPI clock, idles low */
.equ PAD_WL_OUT , PAD_ISO | PAD_IE | PAD_DRIVE_12MA | PAD_SLEWFAST
.equ PAD_WL_D   , PAD_WL_OUT | PAD_SCHMITT
/* delay loop count per half clock period: about 1-2 MHz gSPI clock at
   any clk_sys; tune in stage C2 (newpico2.md) */
.equ CYW_SPI_HALF , CLK_SYS_HZ / 10000000
