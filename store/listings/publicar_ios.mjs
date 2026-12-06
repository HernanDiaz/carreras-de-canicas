// Prepara la versión 1.3 de iOS en App Store Connect (sin enviarla a revisión) con nombre,
// subtítulo, palabras clave, texto promocional y descripción en todos los idiomas.
import { T, description, IOS_LANG } from "./textos.mjs";
import { asc } from "../../.secrets/asc.mjs";
const APP = "6817091904";
const VERSION = "1.3";
const show = r => r.status < 300 ? "" : (r.json?.errors?.map(e => e.detail || e.title).join(" | ") ?? r.text).slice(0, 400);

// 1. Versión 1.3 (se crea si no existe)
let vs = await asc("GET", `/v1/apps/${APP}/appStoreVersions?filter[versionString]=${VERSION}&filter[platform]=IOS`);
let ver = vs.json.data[0];
if (!ver) {
	const r = await asc("POST", "/v1/appStoreVersions", { data: { type: "appStoreVersions",
		attributes: { platform: "IOS", versionString: VERSION },
		relationships: { app: { data: { type: "apps", id: APP } } } } });
	console.log("crear versión", r.status, show(r));
	ver = r.json.data;
}
console.log("versión", ver.id, ver.attributes.appStoreState ?? ver.attributes.appVersionState);

// 2. Textos de la versión (descripción, palabras clave, promocional, novedades)
const have = Object.fromEntries((await asc("GET", `/v1/appStoreVersions/${ver.id}/appStoreVersionLocalizations?limit=50`)).json.data.map(x => [x.attributes.locale, x.id]));
for (const [l, t] of Object.entries(T)) {
	const locale = IOS_LANG[l];
	const attributes = { description: description(l, 13, "ios"), keywords: t.keywords, promotionalText: t.promo, whatsNew: t.promo };
	const r = have[locale]
		? await asc("PATCH", `/v1/appStoreVersionLocalizations/${have[locale]}`, { data: { type: "appStoreVersionLocalizations", id: have[locale], attributes } })
		: await asc("POST", "/v1/appStoreVersionLocalizations", { data: { type: "appStoreVersionLocalizations", attributes: { locale, ...attributes },
			relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: ver.id } } } } });
	console.log("versión", locale, r.status, show(r));
}

// 3. Nombre y subtítulo (en la información de la app que se puede editar)
const infos = (await asc("GET", `/v1/apps/${APP}/appInfos`)).json.data;
const info = infos.find(i => !["READY_FOR_SALE", "READY_FOR_DISTRIBUTION"].includes(i.attributes.appStoreState ?? i.attributes.state)) ?? infos[0];
console.log("appInfo", info.id, info.attributes.appStoreState ?? info.attributes.state);
const haveInfo = Object.fromEntries((await asc("GET", `/v1/appInfos/${info.id}/appInfoLocalizations?limit=50`)).json.data.map(x => [x.attributes.locale, x.id]));
for (const [l, t] of Object.entries(T)) {
	const locale = IOS_LANG[l];
	const attributes = { name: t.ios_name, subtitle: t.subtitle };
	const r = haveInfo[locale]
		? await asc("PATCH", `/v1/appInfoLocalizations/${haveInfo[locale]}`, { data: { type: "appInfoLocalizations", id: haveInfo[locale], attributes } })
		: await asc("POST", "/v1/appInfoLocalizations", { data: { type: "appInfoLocalizations", attributes: { locale, ...attributes },
			relationships: { appInfo: { data: { type: "appInfos", id: info.id } } } } });
	console.log("info", locale, r.status, show(r));
}
