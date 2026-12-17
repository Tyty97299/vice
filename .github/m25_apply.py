import base64, lzma, os, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
parts = []
for i in range(14):
    p = os.path.join(root, '.github', 'm25_patch_%d.b64' % i)
    with open(p, 'r', encoding='utf-8') as f:
        parts.append(''.join(f.read().split()))
data = ''.join(parts)
patch = lzma.decompress(base64.b64decode(data))
with open('/tmp/m25.patch', 'wb') as f:
    f.write(patch)
print('patch bytes', len(patch))
