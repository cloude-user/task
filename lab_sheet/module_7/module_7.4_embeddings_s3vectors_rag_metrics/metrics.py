import math


def m(name, TP, FP, FN, TN):
    n = TP + FP + FN + TN
    acc = (TP + TN) / n
    p = TP / (TP + FP) if TP + FP else 0
    r = TP / (TP + FN)
    f = 2 * p * r / (p + r) if p + r else 0
    print(f"{name:20} acc={acc:.3f} precision={p:.3f} recall={r:.3f} f1={f:.3f}")


m("Model 1", 90, 10, 15, 85)
m("Model 2", 60, 5, 45, 90)
m("Always says normal", 0, 0, 10, 990)

y = [200, 250, 300, 350]
p = [210, 240, 330, 340]
mae = sum(abs(a - b) for a, b in zip(y, p)) / 4
rmse = math.sqrt(sum((a - b) ** 2 for a, b in zip(y, p)) / 4)
print(f"regression MAE={mae:.1f} RMSE={rmse:.1f}")
