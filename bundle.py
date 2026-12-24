#!/usr/bin/env python3
"""Pack a Godot web export (build/crazygames) into one self-contained HTML
playtest file. Usage: bundle.py <export_dir> <out.html> <variant-letter>
Playtest only: the CrazyGames SDK is switched off and each variant gets its
own save (IndexedDB name suffixed with the variant)."""
import base64, gzip, pathlib, re, sys

src, out, variant = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
read = lambda n: (src / n).read_bytes()
b64 = lambda b: base64.b64encode(b).decode()

files = {}  # name -> (mime, gzipped base64)
for name, mime in [("index.wasm", "application/wasm"), ("index.pck", "application/octet-stream"),
                   ("index.audio.worklet.js", "text/javascript"),
                   ("index.audio.position.worklet.js", "text/javascript")]:
    files[name] = (mime, b64(gzip.compress(read(name), 9)))
for p in sorted((src / "music").glob("*.ogg")):
    files["music/" + p.name] = ("audio/ogg", b64(gzip.compress(p.read_bytes(), 9)))

SHIM = r"""
(function(){
  var V = %r;
  var idbOpen = indexedDB.open.bind(indexedDB);
  indexedDB.open = function(n, v){ n = n + '-proto-' + V; return v === undefined ? idbOpen(n) : idbOpen(n, v); };
  var urls = {}, blobs = {};
  function key(u){ u = String(u && u.url || u).split('?')[0];
    for (var k in window.PP_FILES) if (u === k || u.slice(-k.length - 1) === '/' + k) return k; return null; }
  window.ppReady = Promise.all(Object.keys(window.PP_FILES).map(async function(k){
    var f = window.PP_FILES[k], bin = atob(f[1]), a = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) a[i] = bin.charCodeAt(i);
    var s = new Blob([a]).stream().pipeThrough(new DecompressionStream('gzip'));
    blobs[k] = new Blob([await new Response(s).arrayBuffer()], {type: f[0]});
    urls[k] = URL.createObjectURL(blobs[k]);
  }));
  var realFetch = window.fetch.bind(window);
  window.fetch = function(u, o){ var k = key(u); if (!k) return realFetch(u, o);
    return window.ppReady.then(function(){ return new Response(blobs[k], {status: 200,
      headers: {'Content-Type': window.PP_FILES[k][0], 'Content-Length': String(blobs[k].size)}}); }); };
  if (window.AudioWorklet) { var add = AudioWorklet.prototype.addModule;
    AudioWorklet.prototype.addModule = function(u, o){ var k = key(u); return add.call(this, k ? 'data:text/javascript;base64,' + window.PP_WORKLETS[k] : u, o); }; }
  var A = window.Audio;
  window.Audio = function(u){ if (u === undefined) return new A();
    var k = key(u) || key(String(u).replace(/\.mp3$/, '.ogg')); return new A(k && urls[k] ? urls[k] : u); };
  window.Audio.prototype = A.prototype;
})();
""" % variant

html = (src / "index.html").read_text()

def swap(old, new, count=1):
    global html
    if old not in html:
        sys.exit("bundle: not found in index.html: " + old[:60])
    html = html.replace(old, new, count)

def inline_js(name):
    return "<script>" + read(name).decode().replace("</script", "<\\/script") + "</script>"

# CrazyGames SDK off (same path the game already takes on itch.io).
swap(r"if(/(^|\.)itch\.(zone|io)$/.test(location.hostname))", "if(true)")
html = re.sub(r'\s*<link[^>]*(icon)[^>]*>', '', html)
swap('src="index.png"', 'src="data:image/png;base64,' + b64(read("index.png")) + '"')
data = "<script>window.PP_WORKLETS={" + ",".join('"%s":"%s"' % (n, b64(read(n))) for n in files if n.endswith("worklet.js")) + "};window.PP_FILES={" + ",".join(
    '"%s":["%s","%s"]' % (k, m, d) for k, (m, d) in files.items()) + "};" + SHIM + "</script>"
swap("<head>", "<head>\n" + data)
swap('<script src="loading.js"></script>', inline_js("loading.js"))
swap('<script src="index.js"></script>', inline_js("index.js"))
swap("engine.startGame({", "window.ppReady.then(() => engine.startGame({")
swap("}).then(() => {\n\t\t\tsetStatusMode('hidden');", "})).then(() => {\n\t\t\tsetStatusMode('hidden');")
out.write_text(html)
print(out, "%.1f MB" % (out.stat().st_size / 1e6))
