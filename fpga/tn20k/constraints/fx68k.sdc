// SPDX-License-Identifier: MIT
// The MC68008 of the Tang Nano 20K (m68008_fx_sub.v, instance soc/sube, FX68K = soc/sube/cpu): the registers of the core only change at its two clock
// enables enPhi1 and enPhi2, which are CDIV / 2 system clocks apart (and CDIV clocks from the same one to itself), so a path from a register of the core
// to another one has CDIV / 2 clocks, not one (build.sh fills in @H@ and @H1@).  The paths of the bus wrapper (m68008_fx_sub.v) are left at one clock.
set_multicycle_path -from [get_regs {soc/sube/cpu/*}] -to [get_regs {soc/sube/cpu/*}] -setup -end @H@
set_multicycle_path -from [get_regs {soc/sube/cpu/*}] -to [get_regs {soc/sube/cpu/*}] -hold -start @H1@
