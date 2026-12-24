"""从系统字体生成 PDF 导出的中文字体子集（GB2312 + ASCII）。

用法: python subset_font.py <输入字体> <输出ttf>
"""
import sys

from fontTools import subset

src, dst = sys.argv[1], sys.argv[2]

# GB2312 全字符集（区号 0xA1-0xF7, 位号 0xA1-0xFE，含每区最后一位）
chars = set()
for hi in range(0xA1, 0xF8):
    for lo in range(0xA1, 0xFF):
        try:
            chars.add(bytes([hi, lo]).decode("gb2312"))
        except UnicodeDecodeError:
            pass
# ASCII 可打印 + 常用符号
for cp in range(0x20, 0x7F):
    chars.add(chr(cp))
for ch in "①②③④⑤⑥⑦⑧⑨⑩×÷±≈≠≤≥√∑∏∞∫∂∇αβγδθλμπστφω℃·…—–“”‘’、。，；：？！《》（）【】「」『』☐✓　":
    chars.add(ch)

opts = subset.Options()
opts.name_IDs = ["*"]
opts.notdef_outline = True
opts.recalc_bounds = True
opts.drop_tables += ["FFTM"]
opts.hinting = False
opts.layout_features = []
opts.flavor = None
font = subset.load_font(src, opts)
sub = subset.Subsetter(options=opts)
sub.populate(text="".join(chars))
sub.subset(font)
subset.save_font(font, dst, opts)
print(f"subset saved: {dst}, glyphs kept: {len(chars)}")
