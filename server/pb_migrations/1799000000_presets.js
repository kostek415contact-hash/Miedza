/// <reference path="../pb_data/types.d.ts" />
// Nowy rodzaj wpisu: gotowe zestawy. Rola dostaje do nich takie same prawa,
// jakie ma do zabiegów.
migrate((app) => {
  const grants = app.findCollectionByNameOrId("grants");
  const rows = app.findAllRecords("grants").map((r) => ({
    role: r.get("role"),
    kind: r.get("kind"),
  }));
  for (const { role, kind } of rows) {
    const prefix = kind === "treatment" ? "" : kind === "v:treatment" ? "v:"
      : kind === "d:treatment" ? "d:" : null;
    if (prefix === null) continue;
    const row = new Record(grants);
    row.set("role", role);
    row.set("kind", prefix + "preset");
    if (prefix === "v:") row.set("sees", "preset");
    if (prefix === "d:") row.set("removes", "preset");
    app.save(row);
  }
}, (app) => {
  for (const r of app.findAllRecords("grants")) {
    if (String(r.get("kind")).endsWith("preset")) app.delete(r);
  }
});
