--
--  Copyright (C) 2025-2026, Vadim Godunko <vgodunko@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
--

pragma Ada_2022;

with A0B.STM32G4.Peripherals.FLASH;
with A0B.STM32G4.Peripherals.PWR;
with A0B.STM32G4.Peripherals.RCC;

package body A0B.STM32G4.Startup_Utilities is

   -------------------------------------
   -- Generic_Configure_System_Clocks --
   -------------------------------------

   procedure Generic_Configure_System_Clocks is
      use type A0B.STM32G4.Peripherals.RCC.RCC_CFGR_SW_Field;
      use type A0B.Types.Unsigned_32;

   begin
      --  0. Enable clock of the PWR peripheral.

      declare
         Aux : A0B.STM32G4.Peripherals.RCC.RCC_APB1ENR1_Register
           with Unreferenced;

      begin
         A0B.STM32G4.Peripherals.RCC.RCC_APB1ENR1 :=
           (@ with delta PWREN => True);

         Aux := A0B.STM32G4.Peripherals.RCC.RCC_APB1ENR1;
         --  Ensure the write to the register is completed.
      end;

      --  1. Program the VOS bits to “01” in the PWR_CR1 register.
      --
      --  2. Wait until the VOSF flag is cleared in the PWR_SR2 register.

      A0B.STM32G4.Peripherals.PWR.PWR_CR1 :=
        (@ with delta
           VOS => A0B.STM32G4.Peripherals.PWR.Range_1);  --  01: Range 1

      while A0B.STM32G4.Peripherals.PWR.PWR_SR2.VOSF loop
         null;
      end loop;

      --  3. Adjust number of wait states according new frequency target in
      --  Range 1 (LATENCY bits in the FLASH_ACR).

      A0B.STM32G4.Peripherals.FLASH.FLASH_ACR :=
        (@ with delta
           LATENCY => A0B.Types.Unsigned_4 (FLASH_LATENCY),
           PRFTEN  => True,   --  1: Prefetch enabled
           ICEN    => True,   --  1: Instruction cache is enabled
           DCEN    => True);  --  1: Data cache is enabled

      while
        A0B.Types.Unsigned_32
          (A0B.STM32G4.Peripherals.FLASH.FLASH_ACR.LATENCY)
             /= FLASH_LATENCY
      loop
         null;
      end loop;

      --  4. ... Select the Range 1 normal mode by setting R1MODE bit in the
      --  PWR_CR5 register.

      A0B.STM32G4.Peripherals.PWR.PWR_CR5.R1MODE := True;

      --  Activate HSE clock/crystal

      A0B.STM32G4.Peripherals.RCC.RCC_CR :=
        (@ with delta
           HSEBYP => False,  --  0: HSE crystal oscillator not bypassed
           HSEON  => True);  --  1: HSE oscillator ON

      while not A0B.STM32G4.Peripherals.RCC.RCC_CR.HSERDY loop
         null;
      end loop;

      --  Configure PLL

      A0B.STM32G4.Peripherals.RCC.RCC_PLLCFGR :=
        (@ with delta
           PLLSRC  => A0B.STM32G4.Peripherals.RCC.HSE,
           --  11: HSE clock selected as PLL clock entry
           PLLM    => A0B.Types.Unsigned_4 (PLL_M - 1),
           PLLN    => A0B.Types.Unsigned_7 (PLL_N),
           PLLPEN  => False,  --  0: PLL “P” clock output disabled
           --  PLLP    :=
           --    (case PLL_P is
           --        when 7      => A0B.STM32G4.Peripherals.RCC.PLLP_7,
           --        when 17     => A0B.STM32G4.Peripherals.RCC.PLLP_17,
           --        when others => raise Program_Error);
           --  XXX PLLP is not used, see PLLPDIV
           PLLQEN  => False,  --  0: PLL “Q” clock output disabled
           PLLQ    =>
             (case PLL_Q is
                 when 2      => A0B.STM32G4.Peripherals.RCC.PLLQ_2,
                 when 4      => A0B.STM32G4.Peripherals.RCC.PLLQ_4,
                 when 6      => A0B.STM32G4.Peripherals.RCC.PLLQ_6,
                 when 8      => A0B.STM32G4.Peripherals.RCC.PLLQ_8,
                 when others => raise Program_Error),
           PLLREN  => False,  --  0: PLL “R” clock output disabled
           PLLR    =>
             (case PLL_R is
                 when 2      => A0B.STM32G4.Peripherals.RCC.PLLR_2,
                 when 4      => A0B.STM32G4.Peripherals.RCC.PLLR_4,
                 when 6      => A0B.STM32G4.Peripherals.RCC.PLLR_6,
                 when 8      => A0B.STM32G4.Peripherals.RCC.PLLR_8,
                 when others => raise Program_Error),
           PLLPDIV => A0B.Types.Unsigned_5 (PLL_P));

      --  Enable PLL and wait till it is ready

      A0B.STM32G4.Peripherals.RCC.RCC_PLLCFGR.PLLREN := True;
      A0B.STM32G4.Peripherals.RCC.RCC_CR.PLLON := True;

      while not A0B.STM32G4.Peripherals.RCC.RCC_CR.PLLRDY loop
         null;
      end loop;

      --  Configure system clock source and bus prescalers.

      A0B.STM32G4.Peripherals.RCC.RCC_CFGR :=
        (@ with delta
           SW    => A0B.STM32G4.Peripherals.RCC.PLL,
           HPRE  =>
             (case AHB is
                 when 1      => A0B.STM32G4.Peripherals.RCC.SYSCLK_1,
                 when 2      => A0B.STM32G4.Peripherals.RCC.SYSCLK_2,
                 when 4      => A0B.STM32G4.Peripherals.RCC.SYSCLK_4,
                 when 8      => A0B.STM32G4.Peripherals.RCC.SYSCLK_8,
                 when 16     => A0B.STM32G4.Peripherals.RCC.SYSCLK_16,
                 when 64     => A0B.STM32G4.Peripherals.RCC.SYSCLK_64,
                 when 128    => A0B.STM32G4.Peripherals.RCC.SYSCLK_128,
                 when 256    => A0B.STM32G4.Peripherals.RCC.SYSCLK_256,
                 when 512    => A0B.STM32G4.Peripherals.RCC.SYSCLK_512,
                 when others => raise Program_Error),
           PPRE1 =>
             (case APB1 is
                 when 1      => A0B.STM32G4.Peripherals.RCC.HCLK_1,
                 when 2      => A0B.STM32G4.Peripherals.RCC.HCLK_2,
                 when 4      => A0B.STM32G4.Peripherals.RCC.HCLK_4,
                 when 8      => A0B.STM32G4.Peripherals.RCC.HCLK_8,
                 when 16     => A0B.STM32G4.Peripherals.RCC.HCLK_16,
                 when others => raise Program_Error),
           PPRE2 =>
             (case APB2 is
                 when 1      => A0B.STM32G4.Peripherals.RCC.HCLK_1,
                 when 2      => A0B.STM32G4.Peripherals.RCC.HCLK_2,
                 when 4      => A0B.STM32G4.Peripherals.RCC.HCLK_4,
                 when 8      => A0B.STM32G4.Peripherals.RCC.HCLK_8,
                 when 16     => A0B.STM32G4.Peripherals.RCC.HCLK_16,
                 when others => raise Program_Error));

      while A0B.STM32G4.Peripherals.RCC.RCC_CFGR.SWS
              /= A0B.STM32G4.Peripherals.RCC.PLL
      loop
         null;
      end loop;
   end Generic_Configure_System_Clocks;

end A0B.STM32G4.Startup_Utilities;
