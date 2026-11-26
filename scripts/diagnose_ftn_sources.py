from pathlib import Path

import numpy as np
from PIL import Image


SOURCES = {
    "center": Path(r"E:\data\images\unknown\CenterCircle\ABB359_00C_23_20260501_010000_89.2_11_EE_NORMAL.png"),
    "edge": Path(r"E:\data\images\unknown\Thick-Edge_fork\AEL742_00P_10_20260501_010000_45.9_49_PE_ENGINEER.png"),
    "ring": Path(r"E:\data\images\unknown\RingDots\AAA741_00P_06_20260501_010000_88.7_11_PT_NORMAL.png"),
    "cross": Path(r"E:\data\images\unknown\CrossScratch\ACY807_00C_20_20260501_010000_95.6_4_EE_PWQ.png"),
}

for name, path in SOURCES.items():
    with Image.open(path) as image:
        a = np.asarray(image)
    blocks = a.reshape(32, 200, 32, 200).transpose(0, 2, 1, 3)
    counts = np.isin(blocks, [2, 3, 4, 5, 6, 7]).sum(axis=(2, 3))
    nonzero = [(int(y), int(x), int(counts[y, x])) for y, x in zip(*np.where(counts > 0))]
    top = sorted(nonzero, key=lambda item: item[2], reverse=True)[:20]
    print(name)
    print("  nonzero_chip_count:", len(nonzero))
    print("  max_defect_pixels:", int(counts.max()))
    print("  mean_nonzero:", round(float(counts[counts > 0].mean()), 3) if nonzero else 0.0)
    print("  top_cells_y_x_count:", top)
    print("  counts_above_threshold:", {t: int((counts > t).sum()) for t in (100, 300, 500, 1000, 2000, 5000)})
    for y, x in ((0, 10), (15, 16), (31, 16)):
        values, frequencies = np.unique(blocks[y, x], return_counts=True)
        print("  cell", (y, x), "hist", dict(zip(values.tolist(), frequencies.tolist())))
