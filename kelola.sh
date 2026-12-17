#!/usr/bin/env bash
# ------------------------------------------------------------------
#  kelola.sh  -  pengelola card ROM untuk rom.html (WorksLab Android)
#  Pakai:  bash kelola.sh            (rom.html di folder yang sama)
#          bash kelola.sh /path/ke/rom.html
#          bash kelola.sh --push      (langsung Update Website: commit + push ke GitHub)
#          bash kelola.sh check       (validasi data ROM)
#          bash kelola.sh shot <#> [url]  (set/hapus screenshot)
#  Butuh : bash + python3  (Termux: pkg install python)
#  Backup otomatis disimpan di rom.html.bak sebelum setiap perubahan.
# ------------------------------------------------------------------
PUSH=0; [ "$1" = "--push" ] && { PUSH=1; shift; }
FILE="${1:-$(cd "$(dirname "$0")" && pwd)/rom.html}"
DIR="$(dirname "$FILE")"
[ "$PUSH" = 1 ] || command -v python3 >/dev/null 2>&1 || { echo "python3 belum ada. Termux: pkg install python"; exit 1; }
[ -f "$FILE" ] || { echo "File tidak ketemu: $FILE"; exit 1; }

PY="$(mktemp)"; trap 'rm -f "$PY"' EXIT
cat > "$PY" <<'PYEOF'
import sys, re, json, shutil, datetime
F = sys.argv[1]; cmd = sys.argv[2]; A = sys.argv[3:]
T = open(F, encoding="utf-8").read()
KEYS = ["device","project","name","date","android","status","target","base","developer","patch","region","working","bug","fixed","added","note","links"]
LISTS = ["working","bug","fixed","added","note"]
FIELDS = [("name","Nama ROM"),("date","Tanggal"),("device","Model (code)"),("project","Port / project"),("android","Android"),("status","Build type"),("target","Target device"),("base","Base device"),("developer","Developer"),("patch","Security patch"),("region","Region"),("shot","Screenshot URL")]

def die(m):
    sys.stderr.write(m + "\n"); sys.exit(1)

def span(name="ROMS"):
    m = re.search(r'var\s+%s\s*=\s*\[' % name, T)
    if not m: die("Data %s tidak ketemu di file." % name)
    s = m.end() - 1; i = s; d = 0; n = len(T)
    while i < n:
        c = T[i]
        if c in "\"'":
            q = c; i += 1
            while T[i] != q: i += 2 if T[i] == "\\" else 1
        elif T.startswith("//", i):
            while i < n and T[i] != "\n": i += 1
            continue
        elif T.startswith("/*", i): i = T.index("*/", i) + 1
        elif c == "[": d += 1
        elif c == "]":
            d -= 1
            if d == 0: return s, i + 1
        i += 1
    die("Array %s tidak lengkap." % name)

def js2json(t):
    o = []; i = 0; n = len(t)
    while i < n:
        c = t[i]
        if c in "\"'":
            q = c; i += 1; b = []
            while t[i] != q:
                if t[i] == "\\": b.append(t[i:i+2]); i += 2
                else: b.append(t[i]); i += 1
            i += 1; s = "".join(b)
            if q == "'": s = s.replace("\\'", "'").replace('"', '\\"')
            o.append('"' + s + '"')
        elif t.startswith("//", i):
            while i < n and t[i] != "\n": i += 1
        elif t.startswith("/*", i): i = t.index("*/", i) + 2
        elif c.isalpha() or c == "_":
            j = i
            while j < n and (t[j].isalnum() or t[j] == "_"): j += 1
            k = j
            while k < n and t[k] in " \t\r\n": k += 1
            o.append('"' + t[i:j] + '"' if (k < n and t[k] == ":") else t[i:j]); i = j
        else: o.append(c); i += 1
    return json.loads(re.sub(r",(\s*[\]}])", r"\1", "".join(o)))

S, E = span()
try: ROMS = js2json(T[S:E])
except Exception as x: die("Gagal baca data ROMS: %s" % x)

def js(v): return json.dumps(v, ensure_ascii=False).replace("</", "<\\/")

def gen_obj(r):
    r = dict(r)
    for k in LISTS: r.setdefault(k, [])
    r.setdefault("links", [])
    g = lambda k: "%s:%s" % (k, js(r.get(k, "")))
    ex = [k for k in r if k not in KEYS and r.get(k) not in ("", None)]
    l = [", ".join(g(k) for k in ("device","project","name","date")) + ",",
         ", ".join(g(k) for k in ("android","status","target","base")) + ",",
         ", ".join(g(k) for k in ("developer","patch","region")) + ","]
    for k in LISTS: l.append("%s:%s," % (k, js(r[k])))
    for k in ex: l.append("%s," % g(k))
    ln = ",\n     ".join("{label:%s, url:%s}" % (js(x.get("label","")), js(x.get("url",""))) for x in r["links"])
    l.append("links:[%s]" % (("\n     " + ln + "\n   ") if ln else ""))
    return " { " + "\n   ".join(l) + " }"

def save():
    shutil.copy(F, F + ".bak")
    new = "[\n" + ",\n".join(gen_obj(r) for r in ROMS) + "\n]"
    open(F, "w", encoding="utf-8").write(T[:S] + new + T[E:])

def parse_date(v):
    v = v.strip()
    m = re.fullmatch(r"(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})", v)
    try:
        if m: return datetime.date(int(m[3]), int(m[2]), int(m[1])).isoformat()
        return datetime.date.fromisoformat(v).isoformat()
    except Exception: die("Tanggal salah. Pakai DD-MM-YYYY, contoh 03-12-2027")

def dmy(v):
    try: d = datetime.date.fromisoformat(v); return d.strftime("%d-%m-%Y")
    except Exception: return v

def card(n):
    try: i = int(n) - 1; assert 0 <= i < len(ROMS); return ROMS[i]
    except Exception: die("Nomor card tidak valid.")

def lst(r, sec):
    if sec not in LISTS: die("Section tidak valid.")
    r.setdefault(sec, []); return r[sec]

def idx(a, n):
    try: i = int(a) - 1; assert 0 <= i < n; return i
    except Exception: die("Nomor tidak valid.")

if cmd == "list":
    if not ROMS: print("(belum ada card)"); sys.exit(1)
    for i, r in enumerate(ROMS, 1):
        print("%2d) %s | %s | %s | %s | %s" % (i, dmy(r.get("date","")), r.get("device",""), r.get("project",""), r.get("name",""), r.get("status","")))
elif cmd == "show":
    r = card(A[0])
    for i, (k, l) in enumerate(FIELDS, 1):
        v = r.get(k, ""); print("%2d) %-15s: %s" % (i, l, dmy(v) if k == "date" else v))
    print(" l) %-15s: %d link" % ("Link download", len(r.get("links", []))))
elif cmd == "fkey": print(FIELDS[int(A[0]) - 1][0])
elif cmd == "flabel": print(FIELDS[int(A[0]) - 1][1])
elif cmd == "get":
    v = card(A[0]).get(A[1], ""); print(dmy(v) if A[1] == "date" else v)
elif cmd == "chkdate": print(parse_date(A[0]))
elif cmd == "models":
    for g, lb in (("MODELS", "Select your device"), ("OTHERS", "Other Models")):
        a, b = span(g)
        for m in js2json(T[a:b]): print("%s|%s|%s" % (m.get("code",""), m.get("name",""), lb))
elif cmd in ("mlist", "mget", "madd", "mset", "mdel"):
    G = {"M": "MODELS", "O": "OTHERS"}.get(A[0]) or die("Grup salah.")
    ms, me = span(G); L = js2json(T[ms:me])
    def mgen(L):
        return "[\n" + ",\n".join(" {code:%s,name:%s,brand:%s,ports:%s}" % (js(m.get("code","")), js(m.get("name","")), js(m.get("brand","")), js(m.get("ports", []))) for m in L) + ("\n" if L else "") + "]"
    def allcodes():
        o = []
        for g in ("MODELS", "OTHERS"):
            a, b = span(g); o += [m.get("code") for m in js2json(T[a:b])]
        return o
    def mput(txt):
        shutil.copy(F, F + ".bak"); open(F, "w", encoding="utf-8").write(txt)
    if cmd == "mlist":
        if not L: print("(belum ada model)")
        for i, m in enumerate(L, 1): print("%2d) %s | %s | %s | port: %s" % (i, m.get("code",""), m.get("name",""), m.get("brand",""), ", ".join(m.get("ports", []))))
    elif cmd == "mget":
        m = L[idx(A[1], len(L))]; f = A[2]; print(",".join(m.get("ports", [])) if f == "ports" else m.get(f, ""))
    else:
        pts = lambda v: [x.strip() for x in v.split(",") if x.strip()]
        if cmd == "madd":
            if not A[1].strip(): die("Code tidak boleh kosong.")
            if A[1] in allcodes(): die("Code %s sudah dipakai." % A[1])
            L.append({"code": A[1], "name": A[2], "brand": A[3], "ports": pts(A[4])})
            mput(T[:ms] + mgen(L) + T[me:])
        elif cmd == "mset":
            i = idx(A[1], len(L)); old = L[i].get("code"); new = A[2].strip()
            if not new: die("Code tidak boleh kosong.")
            if new != old and new in allcodes(): die("Code %s sudah dipakai." % new)
            L[i] = {"code": new, "name": A[3], "brand": A[4], "ports": pts(A[5])}
            if new != old:
                rs, re_ = span(); T = T[:rs] + T[rs:re_].replace("device:" + js(old), "device:" + js(new)) + T[re_:]
                ms, me = span(G)
            mput(T[:ms] + mgen(L) + T[me:])
        else:
            i = idx(A[1], len(L)); c = L.pop(i).get("code")
            n = sum(1 for r in ROMS if r.get("device") == c)
            mput(T[:ms] + mgen(L) + T[me:])
            if n: print("Catatan: masih ada %d card yang memakai code %s." % (n, c))
elif cmd == "ports":
    out = []
    m = re.search(r'code:"%s"[^}]*?ports:\[([^\]]*)\]' % re.escape(A[0]), T)
    if m: out += re.findall(r'"([^"]+)"', m.group(1))
    for r in ROMS:
        if r.get("device") == A[0] and r.get("project") not in out: out.append(r.get("project"))
    print("\n".join(out))
elif cmd == "add":
    d, pj, nm, dt, an, st, tg, bs, dv, pa, rg = A[:11]
    ob = {"device": d, "project": pj, "name": nm, "date": parse_date(dt), "android": an, "status": st, "target": tg, "base": bs,
          "developer": dv, "patch": pa, "region": rg, "working": [], "bug": [], "fixed": [], "added": [], "note": [], "links": []}
    if len(A) > 11 and A[11].strip(): ob["shot"] = A[11].strip()
    ROMS.append(ob); save(); print(len(ROMS))
elif cmd == "set":
    r = card(A[0]); k = A[1]; r[k] = parse_date(A[2]) if k == "date" else A[2]; save()
elif cmd == "shot":
    r = card(A[0])
    if len(A) > 1 and A[1].strip(): r["shot"] = A[1].strip()
    else: r.pop("shot", None)
    save(); print("ok")
elif cmd == "del":
    i = idx(A[0], len(ROMS)); ROMS.pop(i); save()
elif cmd == "items":
    for i, x in enumerate(lst(card(A[0]), A[1]), 1): print("%2d) %s" % (i, x))
elif cmd == "count": print(len(lst(card(A[0]), A[1])))
elif cmd == "getinfo":
    L = lst(card(A[0]), A[1]); print(L[idx(A[2], len(L))])
elif cmd == "addinfo": lst(card(A[0]), A[1]).append(A[2]); save()
elif cmd == "setinfo":
    L = lst(card(A[0]), A[1]); L[idx(A[2], len(L))] = A[3]; save()
elif cmd == "delinfo":
    L = lst(card(A[0]), A[1]); L.pop(idx(A[2], len(L))); save()
elif cmd == "links":
    for i, x in enumerate(card(A[0]).setdefault("links", []), 1): print("%2d) %s -> %s" % (i, x.get("label",""), x.get("url","")))
elif cmd == "getlink":
    L = card(A[0]).setdefault("links", []); x = L[idx(A[1], len(L))]; print(x.get("label", "")); print(x.get("url", ""))
elif cmd == "addlink": card(A[0]).setdefault("links", []).append({"label": A[1], "url": A[2]}); save()
elif cmd == "setlink":
    L = card(A[0]).setdefault("links", []); L[idx(A[1], len(L))] = {"label": A[2], "url": A[3]}; save()
elif cmd == "dellink":
    L = card(A[0]).setdefault("links", []); L.pop(idx(A[1], len(L))); save()
elif cmd == "check":
    errs = []
    all_codes = []
    codes = {}
    for g in ("MODELS", "OTHERS"):
        try:
            a, b = span(g)
            for m in js2json(T[a:b]):
                c = m.get("code", "")
                all_codes.append(c)
                if c: codes[c] = g
        except Exception as e:
            errs.append("%s gagal dibaca: %s" % (g, e))
    dups = [c for c in set(all_codes) if all_codes.count(c) > 1]
    if dups: errs.append("code model duplikat: " + ", ".join(dups))
    projs = set()
    try:
        ps, pe = span("PROJECTS")
        for pr in js2json(T[ps:pe]): projs.add(pr.get("id", ""))
    except Exception: pass
    for g in ("MODELS", "OTHERS"):
        try:
            a, b = span(g)
            for m in js2json(T[a:b]):
                for pp in m.get("ports", []): projs.add(pp)
        except Exception: pass
    seen = {}
    for i, r in enumerate(ROMS, 1):
        nm = r.get("name", "?"); dv = r.get("device", ""); pj = r.get("project", "")
        for f in ("device", "project", "name", "date"):
            if not r.get(f): errs.append("card %d (%s): field '%s' kosong" % (i, nm, f))
        try: datetime.date.fromisoformat(r.get("date", ""))
        except Exception: errs.append("card %d (%s): tanggal invalid '%s'" % (i, nm, r.get("date", "")))
        if dv and dv not in codes: errs.append("card %d (%s): device '%s' tidak ada di MODELS/OTHERS" % (i, nm, dv))
        if pj and pj not in projs: errs.append("card %d (%s): project '%s' tidak ada di PROJECTS/ports" % (i, nm, pj))
        k = (dv, pj, nm, r.get("date", ""))
        if k in seen: errs.append("card %d (%s): duplikat dengan card %d" % (i, nm, seen[k]))
        else: seen[k] = i
        for j, lk in enumerate(r.get("links", []), 1):
            if not lk.get("label") or not lk.get("url"):
                errs.append("card %d (%s): link #%d tidak lengkap" % (i, nm, j))
    if not errs: print("OK: %d card, %d model valid" % (len(ROMS), len(all_codes)))
    else:
        for e in errs: print("  ! " + e)
        sys.exit(1)
elif cmd == "datefmt":
    m = re.search(r"function fmt\(d\)\{[^\n]*", T)
    if not m: die("Fungsi fmt() tidak ketemu di file.")
    cur = "dmy" if 'p[2]' in m.group(0) and "slice" in m.group(0) else "long"
    if A[0] == "status": print(cur); sys.exit(0)
    DMY = 'function fmt(d){var p=d.split("-");return("0"+p[2]).slice(-2)+"-"+("0"+p[1]).slice(-2)+"-"+p[0]}'
    LONG = 'function fmt(d){var b=["January","February","March","April","May","June","July","August","September","October","November","December"],p=d.split("-");return b[+p[1]-1]+" "+(+p[2])+", "+p[0]}'
    shutil.copy(F, F + ".bak")
    open(F, "w", encoding="utf-8").write(T[:m.start()] + (DMY if A[0] == "dmy" else LONG) + T[m.end():])
else: die("Perintah tidak dikenal: " + cmd)
PYEOF

p() { python3 "$PY" "$FILE" "$@"; }
B=$'\e[1m'; G=$'\e[32m'; Y=$'\e[33m'; R=$'\e[31m'; C=$'\e[36m'; N=$'\e[0m'
ok()  { echo "${G}✔ $*${N}"; }
err() { echo "${R}✘ $*${N}"; }
pause() { echo; read -r -p "Enter untuk lanjut..." _; }
ask() { read -e -r -i "$2" -p "$1: " "$3"; }   # label, default, nama variabel

SEC=(working bug fixed added note)
SECL=("Work" "Bug" "Bug Fixed" "Added" "Note")

ask_date() { # nama variabel, default (DD-MM-YYYY)
  local v iso
  while true; do
    read -e -r -i "$2" -p "Tanggal (DD-MM-YYYY): " v
    if iso=$(p chkdate "$v" 2>&1); then printf -v "$1" '%s' "$v"; return; else err "$iso"; fi
  done
}

pick_card() {
  p list || return 1
  echo; read -r -p "Nomor card (0 = batal): " CARD
  [[ "$CARD" =~ ^[0-9]+$ ]] && (( CARD > 0 )) || return 1
  p get "$CARD" name >/dev/null 2>&1 || { err "Nomor tidak ada."; return 1; }
}

pick_sec() {
  echo
  for i in "${!SEC[@]}"; do printf " %d) %-10s (%s item)\n" $((i+1)) "${SECL[$i]}" "$(p count "$CARD" "${SEC[$i]}")"; done
  read -r -p "Pilih bagian (0 = batal): " s
  [[ "$s" =~ ^[1-5]$ ]] || return 1
  SK="${SEC[$((s-1))]}"; SL="${SECL[$((s-1))]}"
}

# ---------- 1. Add Card ----------
add_card() {
  echo "${B}== Add Card ==${N}"
  local models dev pj nm dt an st tg bs dv pa rg n sh
  mapfile -t models < <(p models)
  if ((${#models[@]})); then
    echo "Model yang ada:"; for i in "${!models[@]}"; do IFS='|' read -r c nm lb <<<"${models[$i]}"; echo " $((i+1))) $c  ($nm) · $lb"; done
    read -r -p "Pilih nomor atau ketik code baru: " n
    if [[ "$n" =~ ^[0-9]+$ ]] && (( n>=1 && n<=${#models[@]} )); then IFS='|' read -r dev _ <<<"${models[$((n-1))]}"; else dev="$n"; fi
  else read -r -p "Code model (contoh X6880): " dev; fi
  [ -z "$dev" ] && { err "Dibatalkan."; return; }
  local ports; mapfile -t ports < <(p ports "$dev")
  if ((${#ports[@]})); then
    echo "Port untuk $dev:"; for i in "${!ports[@]}"; do echo " $((i+1))) ${ports[$i]}"; done
    read -r -p "Pilih nomor atau ketik port baru: " n
    if [[ "$n" =~ ^[0-9]+$ ]] && (( n>=1 && n<=${#ports[@]} )); then pj="${ports[$((n-1))]}"; else pj="$n"; fi
  else read -r -p "Port / project (contoh HiOS): " pj; fi
  [ -z "$pj" ] && { err "Dibatalkan."; return; }
  ask "Nama ROM" "$pj " nm
  ask_date dt "$(date +%d-%m-%Y)"
  ask "Android" "Android 16" an
  ask "Build type (Release/Beta/...)" "Release" st
  ask "Target device" "" tg
  ask "Base device" "-" bs
  ask "Developer" "-" dv
  ask "Security patch" "-" pa
  ask "Region" "-" rg
  read -r -p "Screenshot URL (kosong = skip): " sh
  n=$(p add "$dev" "$pj" "$nm" "$dt" "$an" "$st" "$tg" "$bs" "$dv" "$pa" "$rg" "$sh") || { err "Gagal menambah card."; return; }
  ok "Card #$n ditambahkan."
  echo "Link download (kosongkan label kalau sudah selesai):"
  local lb ur
  while true; do
    read -r -p "  Label (contoh: Flashable zip (recovery)): " lb; [ -z "$lb" ] && break
    read -r -p "  URL: " ur; p addlink "$n" "$lb" "$ur" && ok "Link ditambahkan."
  done
  read -r -p "Isi information (Work/Bug/dll) sekarang? [y/N] " y
  [[ "$y" =~ ^[yY]$ ]] && { CARD=$n; info_add_loop; }
}

# ---------- 2. Edit Card ----------
links_menu() {
  while true; do
    echo; echo "${B}Link download${N}"; p links "$CARD"
    read -r -p "[a] tambah  [e] edit  [d] hapus  [0] kembali : " c
    case "$c" in
      a) read -r -p "Label: " lb; read -r -p "URL: " ur; [ -n "$lb" ] && p addlink "$CARD" "$lb" "$ur" && ok "Ditambahkan." ;;
      e) read -r -p "Nomor link: " n; mapfile -t cur < <(p getlink "$CARD" "$n") || { err "Nomor tidak ada."; continue; }
         ask "Label" "${cur[0]}" lb; ask "URL" "${cur[1]}" ur; p setlink "$CARD" "$n" "$lb" "$ur" && ok "Disimpan." ;;
      d) read -r -p "Nomor link: " n; p dellink "$CARD" "$n" && ok "Dihapus." ;;
      0|"") return ;;
    esac
  done
}
edit_card() {
  echo "${B}== Edit Card ==${N}"; pick_card || return
  while true; do
    echo; p show "$CARD"
    read -r -p "Nomor yang diubah (l = link, 0 = selesai): " f
    [[ "$f" == 0 || -z "$f" ]] && return
    [[ "$f" == l ]] && { links_menu; continue; }
    [[ "$f" =~ ^[0-9]+$ ]] || { err "Pilihan salah."; continue; }
    local key lab cur v
    key=$(p fkey "$f" 2>/dev/null) || { err "Nomor tidak ada."; continue; }
    lab=$(p flabel "$f"); cur=$(p get "$CARD" "$key")
    if [ "$key" = date ]; then ask_date v "$cur"; else ask "$lab" "$cur" v; fi
    p set "$CARD" "$key" "$v" && ok "$lab diperbarui."
  done
}

# ---------- 3. Add Information ----------
info_add_loop() {
  while true; do
    pick_sec || return
    echo "Tambah ke ${B}$SL${N} (kosongkan teks = ganti bagian):"
    while true; do
      read -r -p "  + " t; [ -z "$t" ] && break
      p addinfo "$CARD" "$SK" "$t" && ok "Ditambahkan ke $SL."
    done
  done
}
add_info() { echo "${B}== Add Information ==${N}"; pick_card || return; info_add_loop; }

# ---------- 4. Edit Information ----------
edit_info() {
  echo "${B}== Edit Information ==${N}"; pick_card || return
  while true; do
    pick_sec || return
    while true; do
      echo; echo "${B}$SL${N}"; p items "$CARD" "$SK"
      [ "$(p count "$CARD" "$SK")" = 0 ] && { echo "(kosong)"; break; }
      read -r -p "Nomor item (0 = kembali): " n
      [[ "$n" == 0 || -z "$n" ]] && break
      cur=$(p getinfo "$CARD" "$SK" "$n" 2>/dev/null) || { err "Nomor tidak ada."; continue; }
      read -r -p "[e] edit  [d] hapus : " c
      case "$c" in
        e) ask "Teks" "$cur" t; [ -n "$t" ] && p setinfo "$CARD" "$SK" "$n" "$t" && ok "Diperbarui." ;;
        d) p delinfo "$CARD" "$SK" "$n" && ok "Dihapus." ;;
      esac
    done
  done
}

# ---------- 5. Hapus Card ----------
del_card() {
  echo "${B}== Hapus Card ==${N}"; pick_card || return
  echo "${Y}Akan menghapus card nomor $CARD: $(p get "$CARD" name) ($(p get "$CARD" device))${N}"
  read -r -p "Yakin? ketik 'y' untuk hapus: " y
  [[ "$y" == y ]] && p del "$CARD" && ok "Card dihapus (backup: rom.html.bak)." || echo "Dibatalkan."
}

# ---------- 6. Format tanggal ----------
date_fmt() {
  echo "${B}== Format Tanggal di Situs ==${N}"
  echo "Sekarang: $([ "$(p datefmt status)" = dmy ] && echo 'DD-MM-YYYY (contoh 03-12-2027)' || echo 'November 3, 2027 (bawaan)')"
  echo " 1) DD-MM-YYYY  (contoh 03-12-2027)"
  echo " 2) Kembali ke format bawaan (November 3, 2027)"
  read -r -p "Pilih (0 = batal): " c
  case "$c" in
    1) p datefmt dmy && ok "Tanggal di situs sekarang DD-MM-YYYY." ;;
    2) p datefmt long && ok "Format tanggal dikembalikan ke bawaan." ;;
  esac
}

# ---------- 7. Kelola Model ----------
manage_models() {
  echo "${B}== Kelola Model ==${N}"
  echo " 1) Select your device"; echo " 2) Other Models"
  read -r -p "Pilih grup (0 = batal): " g
  case "$g" in 1) G=M; GL="Select your device" ;; 2) G=O; GL="Other Models" ;; *) return ;; esac
  local cd nm br pt n y c
  while true; do
    echo; echo "${B}$GL${N}"; p mlist "$G"
    read -r -p "[a] tambah  [e] edit  [d] hapus  [0] kembali : " c
    case "$c" in
      a) ask "Code (contoh X6880)" "" cd; [ -z "$cd" ] && continue
         ask "Nama model" "" nm; ask "Brand" "" br; ask "Port (pisah koma, contoh HiOS,XOS)" "" pt
         p madd "$G" "$cd" "$nm" "$br" "$pt" && ok "Model ditambahkan." ;;
      e) read -r -p "Nomor model: " n
         cd=$(p mget "$G" "$n" code 2>/dev/null) || { err "Nomor tidak ada."; continue; }
         nm=$(p mget "$G" "$n" name); br=$(p mget "$G" "$n" brand); pt=$(p mget "$G" "$n" ports)
         ask "Code" "$cd" cd; ask "Nama model" "$nm" nm; ask "Brand" "$br" br; ask "Port (pisah koma)" "$pt" pt
         p mset "$G" "$n" "$cd" "$nm" "$br" "$pt" && ok "Model diperbarui." ;;
      d) read -r -p "Nomor model: " n; read -r -p "Yakin hapus? [y/N] " y
         [[ "$y" == y ]] && p mdel "$G" "$n" && ok "Model dihapus." ;;
      0|"") return ;;
    esac
  done
}

# ---------- 8. Update Website ----------
update_website() {
  echo "${B}== Update Website ==${N}"
  command -v git >/dev/null 2>&1 || { err "git belum ada. Termux: pkg install git"; return 1; }
  git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || { err "Folder ini belum repo git (git init + git remote add origin ...)."; return 1; }
  grep -qxF '*.bak' "$DIR/.gitignore" 2>/dev/null || echo '*.bak' >> "$DIR/.gitignore"
  git -C "$DIR" add -A
  if git -C "$DIR" diff --cached --quiet; then echo "Tidak ada perubahan baru, coba push commit yang tertunda..."
  else git -C "$DIR" commit -q -m "Update website $(date '+%d-%m-%Y %H:%M')" || { err "Commit gagal. Cek git config user.name / user.email."; return 1; }; fi
  if git -C "$DIR" push -u origin "$(git -C "$DIR" branch --show-current)"; then ok "Website ter-update ke GitHub."; else err "Push gagal. Cek koneksi, token, atau remote origin."; return 1; fi
}

# ---------- 9. Check data ----------
check_data() {
  echo "${B}== Check Data ROM ==${N}"
  p check || err "Ditemukan masalah — lihat pesan di atas."
}

dirty() { [ -n "$(git -C "$DIR" status --porcelain 2>/dev/null)" ]; }
[ "$PUSH" = 1 ] && { update_website; exit $?; }
# CLI langsung: check / shot
[ "$1" = "check" ] && { p check; exit $?; }
[ "$1" = "shot" ] && { shift; p shot "$@"; exit $?; }

while true; do
  clear 2>/dev/null
  echo "${C}${B}WorksLab Android · Kelola rom.html${N}"
  echo "${C}File: $FILE${N}"; echo
  echo " 1) Add Card"
  echo " 2) Edit Card"
  echo " 3) Add Information"
  echo " 4) Edit Information"
  echo " 5) Hapus Card"
  echo " 6) Ubah format tanggal (DD-MM-YYYY)"
  echo " 7) Kelola Model (Select your device / Other Models)"
  echo " 8) Update Website (push ke GitHub)"
  echo " 9) Check Data ROM"
  echo " 0) Keluar"; echo
  read -r -p "Pilih: " m; echo
  case "$m" in
    1) add_card; pause ;;
    2) edit_card; pause ;;
    3) add_info; pause ;;
    4) edit_info; pause ;;
    5) del_card; pause ;;
    6) date_fmt; pause ;;
    7) manage_models; pause ;;
    8) update_website; pause ;;
    9) check_data; pause ;;
    0|q) if dirty; then read -r -p "Ada perubahan yang belum di-push. Update Website sekarang? [y/N] " y; [[ "$y" =~ ^[yY]$ ]] && update_website; fi; exit 0 ;;
    *) err "Pilihan tidak ada."; sleep 1 ;;
  esac
done