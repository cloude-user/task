import socket, time, sys

H = sys.argv[1]
M = sys.argv[2]
s = socket.create_connection((H, 6379), timeout=5)
f = s.makefile('rb')

def cmd(*a):
    b = ('*%d\r\n' % len(a) + ''.join('$%d\r\n%s\r\n' % (len(x), x) for x in a)).encode()
    s.sendall(b)
    l = f.readline()
    if l[:1] == b'$':
        n = int(l[1:])
        if n < 0:
            return None
        return f.read(n + 2)[:-2].decode()
    return l.strip().decode()

def slow(k):
    time.sleep(1.0)
    return 'value-for-' + k

def get(k):
    v = cmd('GET', k)
    if v is not None:
        return v, 'HIT'
    v = slow(k)
    cmd('SET', k, v, 'EX', '60')
    return v, 'MISS'

if M == 'aside':
    for i in range(5):
        t = time.time()
        v, st = get('product:42')
        print(i + 1, st, round((time.time() - t) * 1000), 'ms')
    print('TTL', cmd('TTL', 'product:42'))
elif M == 'set':
    print('SET', cmd('SET', 'keep:1', 'survives', 'EX', '3600'))
elif M == 'get':
    print('GET keep:1 =', cmd('GET', 'keep:1'))
