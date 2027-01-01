// Publica las fichas de Google Play (versión de texto 12 o 13) en todos los idiomas.
// Uso: node publicar_play.mjs 12
import { T, description, PLAY_LANG } from "./textos.mjs";
import { gp } from "../../.secrets/gplay.mjs";
const v = Number(process.argv[2]);
if (![12, 13, 14].includes(v)) throw new Error("versión 12, 13 o 14");
const P = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.hernandiaz.carrerasdecanicas";
const e = (await gp("POST", P + "/edits", {})).json.id;
for (const [l, t] of Object.entries(T)) {
	const lang = PLAY_LANG[l];
	const r = await gp("PUT", `${P}/edits/${e}/listings/${lang}`, { language: lang, title: t.play_title,
		shortDescription: t["short" + v], fullDescription: description(l, v, "play") });
	console.log(lang, r.status, r.status === 200 ? "" : r.text.slice(0, 300));
}
const c = await gp("POST", `${P}/edits/${e}:commit`);
console.log("commit", c.status, c.status === 200 ? "ok" : c.text.slice(0, 600));
