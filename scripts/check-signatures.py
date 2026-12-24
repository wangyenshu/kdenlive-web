#!/usr/bin/env python3
"""Static check for function pointers that are called with a signature other than their own.

  check-signatures.py casts [name ...]   run the compiler front end on every file of the build and list the
                                         function-pointer conversions that change the WebAssembly signature
                                         (SUSPECTS=1 skips C++ files without anything that looks like a cast,
                                         MINUTES=n stops after that time; the next run continues)
  check-signatures.py table [FILE.a ...] inspect the object files: functions whose address is taken, but whose
                                         signature no indirect call in the program uses, functions looked up by name
                                         with an unexpected signature, and direct calls that disagree with the definition
  check-signatures.py erased name ...    list the conversions between functions and void*, which no compiler warning covers

WebAssembly verifies the signature at every indirect call and traps on a mismatch; native platforms do not. Conversions
between types with the same WebAssembly representation (int and enum, any two pointer types) are not reported.
"""
import collections, concurrent.futures as cf, glob, json, os, re, shlex, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); B = ROOT + '/build'; S = ROOT + '/src'; M = S + '/media'
WARN = ['-Wno-everything', '-Wcast-function-type-strict', '-Wincompatible-function-pointer-types', '-Wincompatible-function-pointer-types-strict',
        '-Wdeprecated-non-prototype', '-Wimplicit-function-declaration', '-Wno-error', '-ferror-limit=0', '-fno-caret-diagnostics', '-fno-color-diagnostics', '-fdiagnostics-format=clang', '-ftemplate-backtrace-limit=0']
CLANG = ROOT + '/emsdk/upstream/bin/clang'

# ---------------------------------------------------------------- compile commands
def commands():
    """name -> [(directory, file, arguments)] for everything that is linked into the program"""
    out = collections.defaultdict(list)
    for d in sorted(os.listdir(B)):
        p = f'{B}/{d}'
        if d.startswith('host-') or d in ('kf-kcrash', 'ffmpeg-small', 'stage', 'vfs') or not os.path.exists(p + '/build.ninja'): continue
        for e in json.loads(subprocess.run(['ninja', '-t', 'compdb'], cwd=p, capture_output=True, text=True).stdout or '[]'):
            if e['file'].endswith(('.c', '.cpp', '.cc', '.cxx')) and ' -c ' in e['command'] and 'scan-deps' not in e['command']:
                a = shlex.split(e['command'].split(' && ')[-1] if not e['command'].startswith(':') else e['command'])
                while a and not re.search(r'(em\+\+|emcc|clang\+*)(\.py)?$', a[0]): a.pop(0)
                if a: out[d].append((p, e['file'], a[1:], e.get('output', '')))  # skips host tools
    abi = '-pthread -fwasm-exceptions -sSUPPORT_LONGJMP=wasm -msimd128'.split()
    for n in ('lame', 'fftw'):
        for l in open(f'{ROOT}/logs/{n}.log'):
            m = re.match(r'libtool: compile:\s+\S*emcc (.*)', l)
            if not m: continue
            a = shlex.split(m[1]); f = a[a.index('-c') + 1]
            base = os.path.basename(f)
            dirs = [os.path.dirname(x) for x in glob.glob(f'{B}/{n}/**/{os.path.splitext(base)[0]}.lo', recursive=True)]
            for d in dirs[:4]:
                if f.startswith('/') and os.path.dirname(f).endswith(os.path.relpath(d, f'{B}/{n}')): out[n].append((d, f, a, ''))
    mk = dict(re.findall(r'^(\w+)\s*=\s*(.*)$', open(f'{B}/ffmpeg/ffbuild/config.mak').read(), re.M))
    ff = shlex.split((mk['CPPFLAGS'] + ' ' + mk['CFLAGS']).replace('$(SRC_PATH)', M + '/ffmpeg'))
    for o in glob.glob(f'{B}/ffmpeg/lib*/**/*.o', recursive=True):
        rel = os.path.relpath(o, f'{B}/ffmpeg')[:-2]; lib = rel.split('/')[0][3:]
        for ext in ('.c', '.cpp'):
            for base in (M + '/ffmpeg', B + '/ffmpeg'):
                if os.path.exists(f'{base}/{rel}{ext}'): out['ffmpeg'].append((f'{B}/ffmpeg', f'{base}/{rel}{ext}', ['-I.', f'-I{M}/ffmpeg'] + ([f'-I{M}/ffmpeg/lib{lib}'] if rel.count('/') > 1 else []) + ff + [f'-DHAVE_AV_CONFIG_H', f'-DBUILDING_{lib}'], ''))
    mk = dict(re.findall(r'^(\w+)=(.*)$', open(f'{B}/x264/config.mak').read(), re.M))
    for o in glob.glob(f'{B}/x264/**/*.o', recursive=True):
        rel = os.path.relpath(o, f'{B}/x264')[:-2]; m = re.match(r'(.*)-(8|10)$', rel); depth = m[2] if m else None; rel = m[1] if m else rel
        a = shlex.split(mk['CFLAGS'].replace('$(SRCPATH)', M + '/x264')) + ([f'-DHIGH_BIT_DEPTH={int(depth != "8")}', f'-DBIT_DEPTH={depth}'] if depth else [])
        if os.path.exists(f'{M}/x264/{rel}.c'): out['x264'].append((f'{B}/x264', f'{M}/x264/{rel}.c', [x for x in a if x != '-m32'], ''))
    for o in glob.glob(f'{B}/vpx/**/*.o', recursive=True):
        rel = os.path.relpath(o, f'{B}/vpx')[:-2]
        for base in (M + '/libvpx', B + '/vpx'):
            if os.path.exists(f'{base}/{rel}'): out['vpx'].append((f'{B}/vpx', f'{base}/{rel}', abi + ['-I.', f'-I{M}/libvpx', '-DNDEBUG'] + (['-std=gnu++17'] if rel.endswith('.cc') else []), '')); break
    for o in glob.glob(f'{B}/zlib/*.o'):
        out['zlib'].append((f'{B}/zlib', o[:-2] + '.c', abi + ['-D_LARGEFILE64_SOURCE=1', '-DHAVE_HIDDEN', '-I.'], ''))
    F = M + '/ffmpeg'; C = ROOT + '/compat'; P = ROOT + '/wasm'; io = ['-include', P + '/include/QtCore/wasm_proc_stdio.h']
    ffa = abi + io + ['-Dmain=ffmpeg_main', '-DHAVE_AV_CONFIG_H=0', f'-I{B}/ffmpeg', f'-I{F}', f'-I{F}/fftools', f'-I{F}/compat/stdbit'] + [x for h in ('libavcodec/codec_desc.h', 'libavcodec/version.h', 'libavformat/version.h', 'libavfilter/version.h') for x in ('-include', h)]
    for f in glob.glob(F + '/fftools/ffmpeg*.c') + [F + f'/fftools/{x}.c' for x in ('cmdutils', 'opt_common', 'sync_queue', 'thread_queue', 'graph/graphprint')] + glob.glob(F + '/fftools/textformat/*.c') + [C + '/programs/resman_stub.c']:
        out['programs'].append((B + '/programs', f, ffa, ''))
    for f in ('melt', 'io'): out['programs'].append((B + '/programs', f'{S}/mlt/src/melt/{f}.c', abi + io + [f'-I{P}/include/mlt-7', '-DVERSION="7.42.0"', '-DMELT_NOSDL', '-Dmain=melt_main', '-include', 'sys/select.h'], ''))
    for f in (C + '/dl/wasm_dl.c', C + '/programs/sysv_shm.c', C + '/sdl/wasm_audio.c', B + '/programs/registry.c'): out['programs'].append((B + '/programs', f, abi + [f'-I{C}/dl', f'-I{C}/sdl', '-DWASM_DL_IMPL'], ''))
    q = S + '/qtbase/src/3rdparty'
    out['programs'].append((B + '/programs', q + '/harfbuzz-ng/src/hb-ft.cc', abi + ['-DHAVE_FREETYPE=1', '-DHB_EXTERN=', '-DHAVE_PTHREAD=1', f'-I{q}/harfbuzz-ng/src', f'-I{q}/harfbuzz-ng/include/harfbuzz', f'-I{q}/freetype/include'], ''))
    return out

def front_end(entry, base, extra):
    d, f, args, _ = entry; a = []; skip = 0
    for i, x in enumerate(args):
        if skip: skip -= 1; continue
        if x in ('-o', '-MF', '-MT', '-MQ', '-s'): skip = 1; continue
        if x == '-Xclang' and args[i + 1] == '-include-pch': skip = 3; continue  # the header itself is included as well
        if x.startswith(('@', '-fmodule', '-fprofile')): continue
        if x in ('-c', '-MD', '-MP', '-MMD', '-w') or x == f or (x.startswith('-W') and not x.startswith('-Wl')) or re.match(r'-s[A-Z]', x) or x.startswith(('-O', '-g', '-flto')) and x != '-gdwarf': continue
        if x == args[-1] and x.endswith(('.c', '.cpp', '.cc', '.cxx')): continue
        if x.startswith('-msse'): a += ['-D__SSE__=1', '-D__SSE2__=1']; continue  # as emcc does
        a.append(x)
    std = ['--driver-mode=g++'] if f.endswith(('.cpp', '.cc', '.cxx')) else []
    return subprocess.run([CLANG] + std + base + a + extra + ['-fsyntax-only', f], cwd=d, capture_output=True, text=True, errors='replace')

# ---------------------------------------------------------------- lowering of C types to WebAssembly types
def split_args(s):
    out, depth, cur = [], 0, ''
    for ch in s:
        if ch in '(<[{': depth += 1
        if ch in ')>]}': depth -= 1
        if ch == ',' and depth == 0: out.append(cur); cur = ''
        else: cur += ch
    return [x.strip() for x in out + [cur] if x.strip()]
def lower(t):
    t = re.sub(r'\b(const|volatile|restrict|__restrict|_Nonnull|_Nullable|struct|class|register|_Atomic)\b', '', t).strip()
    if t in ('void', ''): return ''
    if re.search(r'[*&\]]|\(\*|\(\^', t) or t in ('nullptr_t', 'std::nullptr_t', 'va_list', '__builtin_va_list'): return 'i'
    b = re.sub(r'\s+', ' ', t)
    if b in ('float', 'GLfloat', 'mlt_float'): return 'f'
    if b in ('double', 'qreal', 'long double', 'f0r_param_double', 'FT_Double') : return 'd' if b != 'long double' else 'ii'
    if re.fullmatch(r'(unsigned |signed )?long long( int)?|u?int64_t|qu?int64|qlonglong|qulonglong|qsizetype64|__int64|sqlite3_u?int64|off_t|__off_t|mlt_position64|(u?int_?least|u?int_?fast)64_t|intmax_t|uintmax_t', b): return 'l'
    if re.fullmatch(r'(unsigned |signed )?(char|short|int|long|_Bool|bool)( int)?|unsigned|signed|u?int(8|16|32)_t|size_t|ssize_t|u?intptr_t|ptrdiff_t|wchar_t|char(8|16|32)_t|std::size_t|enum .*', b): return 'i'
    return '?' + b
def sig(t):
    """'ret (*)(args)' -> (result, parameters) or None"""
    m = re.search(r'\((?:[\w:]*\s*)?[*&^]+\s*(?:const|noexcept)?\s*\)\s*\(', t) or re.match(r'^[^()]*\s?(\()', t)
    if not m: return None
    ret = t[:m.start()] if t[m.start()] == '(' and m.re.pattern.startswith(r'\((') else t[:m.start(1)]
    i = m.end(); depth = 1; j = i
    while j < len(t) and depth: depth += {'(': 1, ')': -1}.get(t[j], 0); j += 1
    a = split_args(t[i:j - 1]); var = '...' in a; a = [lower(x) for x in a if x not in ('...', 'void')]
    return lower(ret), a + (['i'] if var else [])
def verdict(a, b):
    x, y = sig(a), sig(b)
    if not x or not y: return 'unknown'
    fx, fy = [x[0], *x[1]], [y[0], *y[1]]
    if fx == fy: return 'same'
    if len(fx) == len(fy) and all(p == q or '?' in (p[:1], q[:1]) for p, q in zip(fx, fy)): return 'unknown'
    return 'DIFFERENT'

def desugar(s):  # the last "aka" of a quoted type, or the type itself
    m = re.findall(r"\(aka '((?:[^'])*)'\)", s); return m[-1] if m else re.search(r"'((?:[^'])*)'", s)[1]
BASIC = r'void|int|uint|char|uchar|short|ushort|long|ulong|unsigned|signed|float|double|bool|size_t|ssize_t|qreal|quint\w*|qint\w*|u?int\d+_t|QRgb|uint8|const|struct|enum|std|sizeof|return|if|while'
OBJECT = r'(?:const\s+)?[\w:]+(?:<[^<>]*>)?(?:\s*const)?\s*[*&]'  # reinterpret_cast<Type *>( and the like
CAST = re.compile(r'reinterpret_cast<(?!\s*(?:' + OBJECT + r'|q?u?intptr\w*|std::u?intptr_t|size_t|W?Id|\w*(?:HANDLE|Id)\b))|bit_cast|dlsym|->resolve\(|\.resolve\(|QFunctionPointer|\(\s*\*\s*\)\s*\(|\([ \t]*(?!(?:' + BASIC + r')\b)[A-Za-z_][\w:]*[ \t]*\)[ \t]*(?:&(?!&)|[A-Za-z_(])')
def suspects(name, entries):
    """C++ has no implicit conversion between function types. Select the files that contain a possible cast and, for every
    header that contains one, a file that includes it according to the dependencies recorded by ninja."""
    memo = {}
    def has(f):
        if f not in memo:
            try: t = open(f, errors='replace').read()
            except OSError: t = ''
            t = re.sub(r'/\*.*?\*/', ' ', t, flags=re.S)
            memo[f] = bool(CAST.search(re.sub(r'^[ \t]*#[ \t]*(?:if|elif|include|pragma|undef|error).*$|//.*|"(?:[^"\\\n]|\\.)*"', ' ', t, flags=re.M)))
        return memo[f]
    keep = [e for e in entries if not e[1].endswith(('.cpp', '.cc', '.cxx')) or has(os.path.join(e[0], e[1]))]; chosen = {e[1] for e in keep}
    deps, cur = {}, None
    for l in subprocess.run(['ninja', '-t', 'deps'], cwd=f'{B}/{name}', capture_output=True, text=True).stdout.split('\n'):
        if l and l[0] != ' ': cur = l.split(':')[0]; deps[cur] = []
        elif cur and l.strip(): deps[cur].append(os.path.normpath(os.path.join(f'{B}/{name}', l.strip())))
    by = {e[3]: e for e in entries if e[3]}; heads = collections.defaultdict(list)
    for o, ds in deps.items():
        if o in by:
            for d in ds:
                if d.endswith(('.h', '.hpp', '.moc')) and '/emsdk/' not in d: heads[d].append(o)
    seen = {d for o, ds in deps.items() if o in by and by[o][1] in chosen for d in ds}; extra = 0
    for h, os_ in heads.items():
        if h not in seen and has(h): e = by[os_[0]]; keep.append(e); chosen.add(e[1]); seen.update(deps[os_[0]]); extra += 1
    print(f'{name}: {len(entries)} files, {len(keep)} with a possible cast ({extra} of them for a header)', flush=True); return keep
def casts(names):
    base = subprocess.run([ROOT + '/emsdk/upstream/emscripten/emcc', '--cflags', '-pthread', '-fwasm-exceptions', '-sSUPPORT_LONGJMP=wasm', '-msimd128'], capture_output=True, text=True).stdout.split()
    out = f'{B}/signatures'; os.makedirs(out, exist_ok=True); limit = time.time() + float(os.environ.get('MINUTES', 1e6)) * 60
    todo = commands(); todo = {n: todo[n] for n in names or todo}
    for n, entries in todo.items():
        if os.environ.get('SUSPECTS') and os.path.exists(f'{B}/{n}/build.ninja'): entries = suspects(n, entries)
        log = f'{out}/{n}.log'; done = set(open(f'{out}/{n}.done').read().split('\n')) if os.path.exists(f'{out}/{n}.done') else set()
        left = [e for e in {(e[1], ' '.join(x for x in e[2] if x.startswith('-D'))): e for e in entries}.values() if e[1] + '|' + str(hash_(e)) not in done]
        if left:
            with open(log, 'a') as L, open(f'{out}/{n}.done', 'a') as D, cf.ThreadPoolExecutor(os.cpu_count()) as pool:
                def one(e):
                    if time.time() > limit: return None
                    return e, front_end(e, base, WARN)
                for r in pool.map(one, left):
                    if r is None: continue
                    e, p = r; L.write(f'### {e[1]} rc={p.returncode}\n' + p.stderr); D.write(e[1] + '|' + str(hash_(e)) + '\n') if p.returncode == 0 else None
        text = open(log).read() if os.path.exists(log) else ''
        last = dict(re.findall(r'^### (.*) rc=(\S+)$', text, re.M)); bad = [f for f, r in last.items() if r != '0']
        print(f'{n}: {len(last) - len(bad)} files checked' + (f', {len(bad)} did not parse: {bad[:2]}' if bad else ''), flush=True)
        if time.time() > limit: print('time is up; run again to continue'); return
def hash_(e): import zlib; return zlib.crc32(' '.join(e[2]).encode())
def report():
    """Print the findings. Conversions to and from void (*)(void), the generic function type, are valid if the function is
    converted back to its own type before the call. They are compared as two sets for each library."""
    seen = collections.OrderedDict(); rx = re.compile(r'^([^\s#][^:\n]*):(\d+):(\d+): (?:warning|error): (.*?) \[(-W[\w-]+)(?:,.*)?\]$', re.M); checked = 0
    for log in sorted(glob.glob(f'{B}/signatures/*.log')):
        n = os.path.basename(log)[:-4]; parts = re.split(r'^### (.*) rc=(\S+)$', open(log).read(), flags=re.M)[1:]
        text = ''.join(parts[i + 2] for i in range(0, len(parts), 3) if parts[i + 1] == '0'); checked += len({parts[i] for i in range(0, len(parts), 3) if parts[i + 1] == '0'})
        for f, line, col, msg, flag in rx.findall(text):
            f = os.path.normpath(os.path.join(f'{B}/{n}', f)).replace(ROOT + '/', '')
            t = [desugar(x) for x in re.findall(r"'[^']*'(?: \(aka '[^']*'\))?", msg)]; v = flag
            if len(t) >= 2 and 'non-prototype' not in flag and 'implicit-function' not in flag:
                a, b = (t[0], t[1]) if msg.startswith('cast') else (t[1], t[0]); v = verdict(a, b)
                if v == 'DIFFERENT' and ('', []) in (sig(a), sig(b)) and ('()' not in a + b or not f.endswith('.c')): v = 'stored' if sig(b) == ('', []) else 'restored'; msg = a if v == 'stored' else b
            seen.setdefault((v, f, line, col, msg), n)
    c = collections.Counter(k[0] for k in seen); print(f'{checked} files checked; conversions:', dict(c))
    back = collections.defaultdict(set)
    for (v, f, line, col, msg), n in seen.items():
        if v == 'restored': back[n].add(str(sig(msg)))
    for (v, f, line, col, msg), n in seen.items():
        if v == 'stored' and str(sig(msg)) not in back[n]: print(f'NEVER RESTORED ({n})\t{f}:{line}:{col}\t{msg}')
        if v not in ('same', 'stored', 'restored'): print(f'{v}\t{f}:{line}:{col}\t{msg}')

def erased(names):
    """List the conversions between functions and void*, which are not covered by a compiler warning."""
    base = subprocess.run([ROOT + '/emsdk/upstream/emscripten/emcc', '--cflags', '-pthread', '-fwasm-exceptions', '-sSUPPORT_LONGJMP=wasm', '-msimd128'], capture_output=True, text=True).stdout.split()
    todo = commands(); out = set(); fp = r"'([^']*\(\*\)\([^']*)'(?::'([^']*)')?"
    def one(e):
        t = front_end(e, base, ['-Wno-everything', '-Xclang', '-ast-dump', '-fno-color-diagnostics']).stdout; res = set(); f, line, prev = e[1], '0', None
        for l in t.split('\n'):
            m = re.search(r'<([^<>]*)>', l)
            if m:
                for a, b in re.findall(r'(?:([^\s,:<>]+\.\w+)|line):(\d+):\d+', m[1]):
                    if a: f = a
                    line = b
            c = re.search(r"(?:Cast|InitListExpr)\w* .*?(?:'void \*'|'const void \*').* <BitCast>", l)
            r = re.search(r"CastExpr .*?" + fp + r".* <BitCast>", l)
            if prev:
                kind, pf, pl, pt = prev; x = re.search(fp, l)
                if kind == 'out' and x and 'FunctionToPointerDecay' in l: prev = ('name', pf, pl, x[2] or x[1]); continue
                if kind == 'name':
                    n = re.search(r"Function 0x\w+ '(\w+)' '([^']*)'", l)
                    if n: res.add(('function -> void*', pf, pl, n[1], n[2]))
                    elif 'ParenExpr' in l or 'UnaryOperator' in l: continue
                if kind == 'in' and re.search(r"'(?:const )?void \*'", l): res.add(('void* -> function', pf, pl, '', pt))
                prev = None
            if c: prev = ('out', f, line, '')
            elif r: prev = ('in', f, line, r[2] or r[1])
        return res
    fn = re.compile(r'reinterpret_cast<\s*(?:const\s+)?void\s*\*\s*>\s*\(\s*&?\s*[A-Za-z_]|\(\s*(?:const\s+)?void\s*\*\s*\)\s*&?\s*[A-Za-z_]')
    def cxx(e):  # covered by -Wc++98-compat-pedantic
        t = front_end(e, base, ['-Wno-everything', '-Wc++98-compat-pedantic', '-Wno-error', '-fno-caret-diagnostics', '-fno-color-diagnostics']).stderr
        return {('function <-> void*', m[0] if m[0].startswith('/') else e[0] + '/' + m[0], m[1], '', '') for m in re.findall(r'^(\S+?):(\d+):\d+: warning: cast between pointer-to-function and pointer-to-object', t, re.M)}
    with cf.ThreadPoolExecutor(os.cpu_count()) as pool:
        for n in names:
            c = [e for e in todo[n] if e[1].endswith('.c') or n in ('mlt', 'frei0r')]
            x = [e for e in todo[n] if e not in c and os.path.exists(os.path.join(e[0], e[1])) and fn.search(open(os.path.join(e[0], e[1]), errors='replace').read())]
            for r in list(pool.map(one, c)) + list(pool.map(cxx, x)): out |= {(k, os.path.normpath(os.path.join(B + '/x', f)).replace(ROOT + '/', ''), l, x_, t) for k, f, l, x_, t in r}
    for k, f, l, x, t in sorted(out): g = sig(t); print(f'{k}\t{f}:{l}\t{x}\t{t}\t{g}')

# ---------------------------------------------------------------- object files
class Obj:
    """Types, symbols and relocations of a WebAssembly object file."""
    def __init__(self, data, name):
        self.d, self.name, self.types, self.funcs, self.imports, self.taken, self.called, self.direct = data, name, [], [], [], {}, collections.Counter(), set()
        self.syms = []; relocs = []; p = 8; index = 0; code = None; bodies = []
        while p < len(data):
            sid = data[p]; size, q = self.leb(p + 1); end = q + size
            if sid == 1:
                n, r = self.leb(q)
                for _ in range(n):
                    form = data[r]; r += 1
                    n1, r = self.leb(r); a = data[r:r + n1]; r += n1; n2, r = self.leb(r); b = data[r:r + n2]; r += n2
                    self.types.append((self.t(b), self.t(a)))
            elif sid == 2:
                n, r = self.leb(q)
                for _ in range(n):
                    m, r = self.st(r); f, r = self.st(r); k = data[r]; r += 1
                    if k == 0: ti, r = self.leb(r); self.imports.append((f, ti))
                    elif k == 1: r += 1; r = self.lim(r)
                    elif k == 2: r = self.lim(r)
                    elif k == 3: r += 2
                    elif k == 4: r += 1; _, r = self.leb(r)
            elif sid == 3:
                n, r = self.leb(q)
                for _ in range(n): ti, r = self.leb(r); self.funcs.append(ti)
            elif sid == 0:
                nm, r = self.st(q)
                if nm == 'linking': self.linking(r, end)
                elif nm.startswith('reloc.'):
                    sec, r = self.leb(r); n, r = self.leb(r)
                    for _ in range(n):
                        ty = data[r]; r += 1; off, r = self.leb(r); ix, r = self.leb(r)
                        if ty in (3, 4, 5, 9, 11, 14, 15, 16, 17, 21, 22, 23, 25): _, r = self.leb(r)
                        relocs.append((ty, ix))
            p = end; index += 1
        for ty, ix in relocs:
            if ty in (1, 2, 12, 18, 19, 24) and ix < len(self.syms) and self.syms[ix]: self.taken[self.syms[ix][0]] = self.syms[ix][1]
            if ty == 0 and ix < len(self.syms) and self.syms[ix]: self.direct.add(self.syms[ix][0])
            if ty == 6 and ix < len(self.types): self.called[self.types[ix]] += 1
    def leb(self, p):
        v = s = 0
        while True:
            b = self.d[p]; p += 1; v |= (b & 127) << s; s += 7
            if not b & 128: return v, p
    def st(self, p): n, p = self.leb(p); return self.d[p:p + n].decode('utf8', 'replace'), p + n
    def lim(self, p):
        f, p = self.leb(p); _, p = self.leb(p)
        if f & 1: _, p = self.leb(p)
        return p
    def t(self, b): return ''.join({0x7f: 'i', 0x7e: 'l', 0x7d: 'f', 0x7c: 'd', 0x7b: 'v'}.get(x, 'r') for x in b)
    def linking(self, p, end):
        _, p = self.leb(p)
        while p < end:
            k = self.d[p]; size, p = self.leb(p + 1); q = p; p += size
            if k != 8: continue
            n, q = self.leb(q)
            for _ in range(n):
                kind = self.d[q]; flags, q = self.leb(q + 1); entry = None
                if kind in (0, 2, 4, 5):
                    ix, q = self.leb(q); undefined = flags & 0x10; nm = None
                    if not undefined or flags & 0x40: nm, q = self.st(q)
                    if kind == 0:
                        ti = self.imports[ix][1] if ix < len(self.imports) else self.funcs[ix - len(self.imports)]
                        entry = ((nm or self.imports[ix][0]) + (f' [{self.name}]' if flags & 3 == 2 else ''), self.types[ti], not undefined)
                elif kind == 1:
                    nm, q = self.st(q)
                    if not flags & 0x10: _, q = self.leb(q); _, q = self.leb(q); _, q = self.leb(q)
                elif kind == 3: _, q = self.leb(q)
                self.syms.append(entry)
def members(path):
    data = open(path, 'rb').read()
    if data[:4] == b'\0asm': yield Obj(data, path); return
    p, names = 8, b''
    while p < len(data):
        nm, size = data[p:p + 16].decode().strip(), int(data[p + 48:p + 58]); p += 60; body = data[p:p + size]; p += size + (size & 1)
        if nm == '//': names = body
        if nm.startswith('/') and nm[1:].isdigit(): nm = names[int(nm[1:]):].split(b'\n')[0].decode().rstrip('/')
        if body[:4] == b'\0asm': yield Obj(body, os.path.basename(path) + ':' + nm.rstrip('/'))
def linked():
    """Return the archives and objects on the command line of the final link."""
    c = subprocess.run(['ninja', '-t', 'commands', '-s', 'bin/kdenlive.js'], cwd=B + '/kdenlive', capture_output=True, text=True).stdout
    a = []
    for x in shlex.split(c.replace('&&', ' ')):
        if x.startswith('@'): a += shlex.split(open(f'{B}/kdenlive/{x[1:]}').read()) if os.path.exists(f'{B}/kdenlive/{x[1:]}') else []
        else: a.append(x)
    return list(dict.fromkeys(os.path.normpath(os.path.join(B + '/kdenlive', x)) for x in a if x.endswith(('.a', '.o'))))
def show(t): w = dict(i='i32', l='i64', f='f32', d='f64', v='v128', r='ref'); return '(' + ', '.join(w[x] for x in t[1]) + ') -> ' + (w[t[0]] if t[0] else 'nothing')
# signatures through which symbols are called after a lookup by name
BY_NAME = {'mlt_register': ('', 'i'), 'f0r_init': ('i', ''), 'f0r_deinit': ('', ''), 'f0r_get_plugin_info': ('', 'i'), 'f0r_get_param_info': ('', 'ii'), 'f0r_construct': ('i', 'ii'), 'f0r_destruct': ('', 'i'),
           'f0r_set_param_value': ('', 'iii'), 'f0r_get_param_value': ('', 'iii'), 'f0r_update': ('', 'idii'), 'f0r_update2': ('', 'idiiii')}
def table(files):
    defined, taken, called, where = {}, {}, collections.Counter(), {}; n = looked = bad = 0; undefined = []
    for f in files:
        for o in members(f):
            n += 1; called.update(o.called)
            for e in o.syms:
                if not e: continue
                if e[2]: defined.setdefault(e[0], e[1]); where.setdefault(e[0], o.name)
                elif e[0] in o.direct: undefined.append((e[0], e[1], o.name))  # ignores vtable entries
            for k, t in o.taken.items(): taken.setdefault(k, o.name)
    for name, t in sorted(defined.items()):
        m = re.fullmatch(r'(?:mlt\w+_(mlt_register)|fr_\w+?_(f0r_(?:init|deinit|get_plugin_info|get_param_info|construct|destruct|set_param_value|get_param_value|update2?)))', name)
        if not m or name not in taken: continue
        looked += 1; want = BY_NAME[m[1] or m[2]]
        if t != want: bad += 1; print(f'DIFFERENT\t{name} in {where[name]} is {show(t)}, but is called as {show(want)}')
    print(f'{n} object files; {len(taken)} functions have their address taken; {len(called)} signatures are called indirectly')
    print(f'looked up by name: {looked} functions, {bad} with another signature')
    never = [(k, defined[k], where[k]) for k in taken if k in defined and defined[k] not in called]
    print(f'address taken, signature never called: {len(never)}')
    for k, t, w in sorted(never): print(f'NEVER CALLED\t{k}\t{show(t)}\t{w}')
    direct = {(k, t, defined[k], o) for k, t, o in undefined if k in defined and defined[k] != t and not o.endswith('registry.o')}
    print(f'called directly with one signature, defined with another: {len(direct)}')
    for k, t, u, o in sorted(direct): print(f'DECLARATION\t{k}\t{o} says {show(t)}, defined as {show(u)} in {where[k]}')
if __name__ == '__main__':
    cmd, args = (sys.argv[1] if len(sys.argv) > 1 else ''), sys.argv[2:]
    if cmd == 'casts': casts(args); report()
    elif cmd == 'report': report()
    elif cmd == 'erased': erased(args)
    elif cmd == 'table': table(args or linked())
    else: sys.exit(__doc__)
