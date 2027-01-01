// Cambia solo el texto promocional de iOS (se puede en cualquier momento, también en la versión
// publicada o en revisión). Uso: node promo_ios.mjs 14 1.3 1.4.3
import { T, IOS_LANG } from "./textos.mjs";
import { asc } from "../../.secrets/asc.mjs";
const APP = "6817091904";
const [v, ...versions] = process.argv.slice(2);
const key = v === "13" ? "promo" : "promo" + v;
const byLocale = Object.fromEntries(Object.entries(T).map(([l, t]) => [IOS_LANG[l], t[key]]));
for (const vs of versions) {
	const ver = (await asc("GET", `/v1/apps/${APP}/appStoreVersions?filter[versionString]=${vs}&filter[platform]=IOS`)).json.data[0];
	const locs = (await asc("GET", `/v1/appStoreVersions/${ver.id}/appStoreVersionLocalizations?limit=50`)).json.data;
	for (const l of locs) {
		const text = byLocale[l.attributes.locale];
		if (!text) { console.log(vs, l.attributes.locale, "sin texto"); continue; }
		const r = await asc("PATCH", `/v1/appStoreVersionLocalizations/${l.id}`, { data: { type: "appStoreVersionLocalizations", id: l.id, attributes: { promotionalText: text } } });
		console.log(vs, l.attributes.locale, r.status, r.status < 300 ? "ok" : (r.json?.errors?.map(e => e.detail || e.title).join(" | ") ?? r.text).slice(0, 200));
	}
}
