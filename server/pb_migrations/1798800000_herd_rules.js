/// <reference path="../pb_data/types.d.ts" />
// Dwa nowe rodzaje wpisów ze zwierząt: własne liczby dni i wydana pasza.
// Rola dostaje do nich takie same prawa, jakie ma do kart zwierząt.
const added = ["herd_rule", "feeding"];

migrate((app) => {
  const grants = app.findCollectionByNameOrId("grants");
  const rows = app.findAllRecords("grants").map((r) => ({
    role: r.get("role"),
    kind: r.get("kind"),
  }));
  for (const { role, kind } of rows) {
    const prefix = kind === "animal" ? "" : kind === "v:animal" ? "v:"
      : kind === "d:animal" ? "d:" : null;
    if (prefix === null) continue;
    for (const name of added) {
      const row = new Record(grants);
      row.set("role", role);
      row.set("kind", prefix + name);
      if (prefix === "v:") row.set("sees", name);
      if (prefix === "d:") row.set("removes", name);
      app.save(row);
    }
  }
}, (app) => {
  for (const r of app.findAllRecords("grants")) {
    if (added.some((n) => String(r.get("kind")).endsWith(n))) app.delete(r);
  }
});
