import time, urllib.request, collections, sys
counts=collections.Counter()
end=time.monotonic()+int(sys.argv[1])
while time.monotonic()<end:
    try:
        import json
        with urllib.request.urlopen('http://myapp/',timeout=2) as r:
            counts[json.load(r)['color']]+=1
    except Exception:
        counts['errors']+=1
    time.sleep(.1)
print(dict(counts), 'errors=',counts['errors'])
