import { T, description } from "./textos.mjs";
const len = s => [...s].length;
let bad = 0;
for (const [l, t] of Object.entries(T)) {
	const checks = { play_title: [t.play_title, 30], ios_name: [t.ios_name, 30], subtitle: [t.subtitle, 30], short12: [t.short12, 80], short13: [t.short13, 80], promo: [t.promo, 170], short14: [t.short14, 80], promo14: [t.promo14, 170] };
	const out = [];
	for (const [k, [s, m]] of Object.entries(checks)) { if (len(s) > m) { out.push(`${k} ${len(s)}>${m}`); bad++; } }
	const kb = len(t.keywords); if (kb > 100) { out.push(`keywords ${kb}B`); bad++; }
	for (const v of [12, 13, 14]) for (const s of ["play", "ios"]) { const d = description(l, v, s); if (len(d) > 4000 || d.includes("{C}") || d.includes("undefined")) { out.push("desc " + v + s); bad++; } }
	console.log(l.padEnd(6), out.join("; ") || "ok", "| kw", kb, "car.");
}
console.log(bad ? "FALLOS " + bad : "TODO OK");
