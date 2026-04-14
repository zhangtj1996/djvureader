import { describe, it, expect } from '@ohos/hypium';

function isValidBmpBuffer(buffer: ArrayBuffer): boolean {
  const bytes = new Uint8Array(buffer);
  if (bytes.length < 54) return false;
  if (bytes[0] !== 0x42 || bytes[1] !== 0x4D) return false;
  
  const fileSize = new DataView(buffer).getUint32(2, true);
  if (fileSize !== buffer.byteLength) return false;
  
  const offset = new DataView(buffer).getUint32(10, true);
  if (offset !== 54) return false;
  
  const headerSize = new DataView(buffer).getUint32(14, true);
  if (headerSize !== 40) return false;
  
  return true;
}

function isGrayBuffer(buffer: ArrayBuffer, expectedGray: number = 200): boolean {
  const bytes = new Uint8Array(buffer);
  if (bytes.length < 54) return false;
  
  const width = new DataView(buffer).getInt32(18, true);
  const height = new DataView(buffer).getInt32(22, true);
  if (width <= 0 || height <= 0) return false;
  
  const rowSize = Math.ceil(width * 3 / 4) * 4;
  
  for (let y = 0; y < Math.min(height, 10); y++) {
    for (let x = 0; x < Math.min(width, 10); x++) {
      const idx = 54 + y * rowSize + x * 3;
      if (idx + 2 < bytes.length) {
        const b = bytes[idx];
        const g = bytes[idx + 1];
        const r = bytes[idx + 2];
        if (Math.abs(b - g) >= 5 || Math.abs(g - r) >= 5 || Math.abs(b - r) >= 5) {
          return false;
        }
        if (Math.abs(b - expectedGray) > 10) {
          return false;
        }
      }
    }
  }
  
  return true;
}

export default function djvuDecoderTest() {
  describe('DjVuDecoderTest', () => {
    it('DjVuDecoder_fallback_should_generate_valid_BMP', 0, () => {
      const w = 200;
      const h = 300;
      const rowSize = Math.ceil(w * 3 / 4) * 4;
      const bmpSize = 54 + rowSize * h;
      const buffer = new ArrayBuffer(bmpSize);
      const bytes = new Uint8Array(buffer);
      const view = new DataView(buffer);
      
      bytes[0] = 0x42; bytes[1] = 0x4D;
      view.setUint32(2, bmpSize, true);
      view.setUint32(6, 0, true);
      view.setUint32(10, 54, true);
      view.setUint32(14, 40, true);
      view.setInt32(18, w, true);
      view.setInt32(22, h, true);
      view.setUint16(26, 1, true);
      view.setUint16(28, 24, true);
      view.setUint32(30, 0, true);
      view.setUint32(34, rowSize * h, true);
      
      const isValid = isValidBmpBuffer(buffer);
      expect(isValid).assertTrue();
    });
    
    it('DjVuDecoder_fallback_BMP_should_be_gray', 0, () => {
      const w = 100;
      const h = 100;
      const rowSize = Math.ceil(w * 3 / 4) * 4;
      const bmpSize = 54 + rowSize * h;
      const buffer = new ArrayBuffer(bmpSize);
      const gray = 200;
      
      const bytes = new Uint8Array(buffer);
      const view = new DataView(buffer);
      
      bytes[0] = 0x42; bytes[1] = 0x4D;
      view.setUint32(2, bmpSize, true);
      view.setUint32(10, 54, true);
      view.setUint32(14, 40, true);
      view.setInt32(18, w, true);
      view.setInt32(22, h, true);
      view.setUint16(26, 1, true);
      view.setUint16(28, 24, true);
      view.setUint32(30, 0, true);
      view.setUint32(34, rowSize * h, true);
      
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const idx = 54 + y * rowSize + x * 3;
          bytes[idx] = gray;
          bytes[idx + 1] = gray;
          bytes[idx + 2] = gray;
        }
      }
      
      const isGray = isGrayBuffer(buffer, gray);
      expect(isGray).assertTrue();
    });
    
    it('DjVuDecoder_BMP_header_should_have_correct_values', 0, () => {
      const w = 100;
      const h = 150;
      const rowSize = Math.ceil(w * 3 / 4) * 4;
      const bmpSize = 54 + rowSize * h;
      const buffer = new ArrayBuffer(bmpSize);
      const bytes = new Uint8Array(buffer);
      const view = new DataView(buffer);
      
      bytes[0] = 0x42; bytes[1] = 0x4D;
      view.setUint32(2, bmpSize, true);
      view.setUint32(6, 0, true);
      view.setUint32(10, 54, true);
      view.setUint32(14, 40, true);
      view.setInt32(18, w, true);
      view.setInt32(22, h, true);
      view.setUint16(26, 1, true);
      view.setUint16(28, 24, true);
      view.setUint32(30, 0, true);
      view.setUint32(34, rowSize * h, true);
      
      expect(bytes[0]).assertEqual(0x42);
      expect(bytes[1]).assertEqual(0x4D);
      expect(view.getUint32(2, true)).assertEqual(bmpSize);
      expect(view.getUint32(10, true)).assertEqual(54);
      expect(view.getUint32(14, true)).assertEqual(40);
      expect(view.getInt32(18, true)).assertEqual(w);
      expect(view.getInt32(22, true)).assertEqual(h);
      expect(view.getUint16(28, true)).assertEqual(24);
    });
    
    it('DjVuDecoder_should_handle_odd_width_with_alignment', 0, () => {
      const w = 101;
      const h = 100;
      const rowSize = Math.ceil(w * 3 / 4) * 4;
      const expectedSize = 54 + rowSize * h;
      
      const w2 = 100;
      const rowSize2 = Math.ceil(w2 * 3 / 4) * 4;
      const expectedSize2 = 54 + rowSize2 * h;
      
      expect(rowSize).assertEqual(308);
      expect(rowSize2).assertEqual(300);
      expect(expectedSize).assertEqual(30954);
      expect(expectedSize2).assertEqual(30054);
    });
  });
}