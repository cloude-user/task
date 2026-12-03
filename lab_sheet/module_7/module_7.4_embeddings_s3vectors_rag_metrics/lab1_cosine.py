import math

D = lambda a, b: sum(x * y for x, y in zip(a, b))
C = lambda a, b: D(a, b) / math.sqrt(D(a, a) * D(b, b))

V = {
    "cat": [0.9, 0.1, 0.0],
    "kitten": [0.8, 0.2, 0.0],
    "car": [0.1, 0.9, 0.1],
    "pizza": [0.0, 0.1, 0.9],
}

for a, b in [("cat", "kitten"), ("cat", "car"), ("cat", "pizza"), ("car", "pizza")]:
    print(a, b, round(C(V[a], V[b]), 2))
