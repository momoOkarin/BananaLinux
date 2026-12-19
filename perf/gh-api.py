#!/usr/bin/env python
# perf/gh-api.py <path> [<path> ...]: GitHub's REST API read-only through the local proxy (the pushes' proxy), the
# JSON printed compactly. A path is what follows https://api.github.com/ ; "user/<login>/repos" lists a user's
# repositories (name, language, pushed, description)
import json, sys, urllib.request

PROXY = 'http://127.0.0.1:10808'


def get(path):
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({'http': PROXY, 'https': PROXY}))
    req = urllib.request.Request('https://api.github.com/' + path, headers={'Accept': 'application/vnd.github+json',
                                                                            'User-Agent': 'bananaos-perf-notes'})
    with opener.open(req, timeout=60) as f:
        return json.load(f)


for path in sys.argv[1:]:
    print('=== ' + path)
    try:
        d = get(path)
    except Exception as e:
        print('   ERROR %s' % e)
        continue
    if path.startswith('user/'):
        for r in d:
            print('   %-40s %-8s %s  fork=%s  %s' % (r['name'], r.get('language'), (r.get('pushed_at') or '')[:10],
                                                   r.get('fork'), (r.get('description') or '')[:100]))
    elif isinstance(d, list):
        for r in d:
            if isinstance(r, dict):
                if 'path' in r and 'type' in r:
                    print('   %s %s %s' % (r['type'][:4], r['path'], r.get('size', '')))
                elif 'name' in r:
                    print('   %s  %s' % (r['name'], (r.get('commit') or {}).get('sha', '')[:10]))
                else:
                    print('   ' + json.dumps(r)[:300])
            else:
                print('   ' + str(r)[:300])
    elif isinstance(d, dict):
        keys = ['full_name', 'description', 'default_branch', 'size', 'fork', 'language', 'pushed_at', 'clone_url',
                'homepage', 'message', 'tag_name', 'name', 'published_at']
        print('   ' + '  '.join('%s=%s' % (k, d[k]) for k in keys if k in d))
        if 'assets' in d:
            for a in d['assets']:
                print('   asset %-60s %10d  %s' % (a['name'][:60], a['size'], a['browser_download_url']))
