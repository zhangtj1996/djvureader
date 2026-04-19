import router from '@ohos.router';

@Entry
@Component
struct CopyrightPage {
  build() {
    Column() {
      Row() {
        Text($r('app.string.go_back'))
          .fontSize(16)
          .fontColor($r('app.color.loading_color'))
          .onClick(() => {
            router.back();
          })
      }
      .width('100%')
      .padding(16)
      
      Text($r('app.string.copyright_info'))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 16, bottom: 16 })
      
      Scroll() {
        Text(`-------------------------------------------------------------------
djvureader
Copyright (c) 2026 Tianjian Zhang

This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation; either version 2 of the License, or (at your option) any later version.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

This HarmonyOS software uses libraries compiled from DjVuLibre-3.5, which is covered by the following copyright and license notices:

-------------------------------------------------------------------
DjVuLibre-3.5
Copyright (c) 2002  Leon Bottou and Yann Le Cun.
Copyright (c) 2001  AT&T

This software is subject to, and may be distributed under, the GNU General Public License, either Version 2 of the license, or (at your option) any later version. The license should have accompanied the software or you may obtain a copy of the license from the Free Software Foundation at http://www.fsf.org .

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

DjVuLibre-3.5 is derived from the DjVu(r) Reference Library from Lizardtech Software. Lizardtech Software has authorized us to replace the original DjVu(r) Reference Library notice by the following text:

------------------------------------------------------------------
DjVu (r) Reference Library (v. 3.5)
Copyright (c) 1999-2001 LizardTech, Inc. All Rights Reserved.
The DjVu Reference Library is protected by U.S. Pat. No. 6,058,214 and patents pending.

This software is subject to, and may be distributed under, the GNU General Public License, either Version 2 of the license, or (at your option) any later version. The license should have accompanied the software or you may obtain a copy of the license from the Free Software Foundation at http://www.fsf.org .

The computer code originally released by LizardTech under this license and unmodified by other parties is deemed "the LIZARDTECH ORIGINAL CODE." Subject to any third party intellectual property claims, LizardTech grants recipient a worldwide, royalty-free, non-exclusive license to make, use, sell, or otherwise dispose of the LIZARDTECH ORIGINAL CODE or of programs derived from the LIZARDTECH ORIGINAL CODE in compliance with the terms of the GNU General Public License. This grant only confers the right to infringe patent claims underlying the LIZARDTECH ORIGINAL CODE to the extent such infringement is reasonably necessary to enable recipient to make, have made, practice, sell, or otherwise dispose of the LIZARDTECH ORIGINAL CODE (or portions thereof) and not to any greater extent that may be necessary to utilize further modifications or combinations.

The LIZARDTECH ORIGINAL CODE is provided "AS IS" WITHOUT WARRANTY OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTY OF NON-INFRINGEMENT, OR ANY IMPLIED WARRANTY OF MERCHANTABILITY OR FITNESS FOR A PARTICULAR PURPOSE.
------------------------------------------------------------------`)
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .lineHeight(22)
          .padding(16)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.card_background'))
  }
}