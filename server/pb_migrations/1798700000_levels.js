/// <reference path="../pb_data/types.d.ts" />
// Poziomy dostępu ról: brak, podgląd, edycja, edycja i usuwanie, osobno dla
// rodzaju wpisu. W grants kolumna "sees" mówi, co rola pobiera, a "removes",
// co może usuwać. Faktury to osobny podgląd: bez niego nie ma cen ani kosztów.
const user = '@request.auth.collectionName = "users"';
const active = `${user} && @request.auth.role != "blocked"`;
const owner = '@request.auth.role = "" || @request.auth.role = "owner"';
const viewer = '(@request.auth.role = "viewer" && kind != "document")';
const sees = (kind) =>
  '(@collection.grants:see.role ?= @request.auth.role && ' +
  `@collection.grants:see.sees ?= ${kind})`;
// to, co dotąd widziało każde konto
const kinds = ["parcel", "crop", "treatment", "other_use", "soil_test", "fert_plan",
  "fertilisation", "work", "machine", "note", "photo", "declaration", "certificate",
  "animal_event", "building", "animal", "vet_treatment", "rotation_rule"];
const create = (removes) =>
  `${active} && @request.body.author = @request.auth.id && ((${owner}) || (` +
  "@collection.grants:may.role ?= @request.auth.role && " +
  "@collection.grants:may.kind ?= @request.body.kind && " +
  `(@request.body.ops._deleted:isset = false || ${removes})))`;
const all = '(@collection.grants:del.role ?= @request.auth.role && @collection.grants:del.kind ?= "_delete")';
const one = "(@collection.grants:rm.role ?= @request.auth.role && @collection.grants:rm.removes ?= @request.body.kind)";

migrate((app) => {
  const grants = app.findCollectionByNameOrId("grants");
  grants.fields.add(new TextField({ name: "sees", max: 20 }));
  grants.fields.add(new TextField({ name: "removes", max: 20 }));
  app.save(grants);
  // istniejące role widzą dalej to samo
  const roles = new Set(app.findAllRecords("grants").map((r) => r.get("role")));
  for (const role of roles) {
    for (const kind of kinds) {
      const row = new Record(grants);
      row.set("role", role);
      row.set("kind", `v:${kind}`);
      row.set("sees", kind);
      app.save(row);
    }
  }

  for (const name of ["changes", "records"]) {
    const c = app.findCollectionByNameOrId(name);
    c.listRule = `${active} && ((${owner}) || ${viewer} || ${sees("kind")})`;
    c.viewRule = c.listRule;
    if (name === "changes") c.createRule = create(`${all} || ${one}`);
    app.save(c);
  }

  // skany faktur ukrywamy razem z fakturami
  const photos = app.findCollectionByNameOrId("photos");
  photos.fields.add(new BoolField({ name: "private" }));
  app.save(photos);
  for (const change of app.findRecordsByFilter("changes", 'kind = "document"')) {
    for (const file of app.findRecordsByFilter("photos", "rid = {:rid}", "", 1, 0,
        { rid: change.get("rid") })) {
      file.set("private", true);
      app.save(file);
    }
  }
  photos.listRule = `${active} && (private != true || (${owner}) || ${sees('"document"')})`;
  photos.viewRule = photos.listRule;
  app.save(photos);
}, (app) => {
  for (const name of ["changes", "records", "photos"]) {
    const c = app.findCollectionByNameOrId(name);
    c.listRule = active;
    c.viewRule = active;
    if (name === "changes") c.createRule = create(all);
    app.save(c);
  }
  const photos = app.findCollectionByNameOrId("photos");
  photos.fields.removeByName("private");
  app.save(photos);
  const grants = app.findCollectionByNameOrId("grants");
  grants.fields.removeByName("sees");
  grants.fields.removeByName("removes");
  app.save(grants);
});
