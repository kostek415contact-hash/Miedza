/// <reference path="../pb_data/types.d.ts" />
// Konta pracowników. Rola pusta lub "owner" to właściciel (tak mają konta
// sprzed tej zmiany), "viewer" tylko czyta, "blocked" nie ma dostępu. Pozostałe
// role opisuje kolekcja grants: co rola może dopisywać; wiersz "_delete" pozwala
// usuwać. Rolę "worker" zakładamy od razu, właściciel może ją zmienić.
const user = '@request.auth.collectionName = "users"';
const active = `${user} && @request.auth.role != "blocked"`;
const owner = `${user} && (@request.auth.role = "" || @request.auth.role = "owner")`;
// czego pracownik może dopisywać na początku
const work = ["treatment", "fertilisation", "work", "other_use", "photo", "note",
  "animal", "animal_event", "vet_treatment", "machine"];
const granted =
  "@collection.grants:may.role ?= @request.auth.role && " +
  "@collection.grants:may.kind ?= @request.body.kind && " +
  "(@request.body.ops._deleted:isset = false || " +
  '(@collection.grants:del.role ?= @request.auth.role && @collection.grants:del.kind ?= "_delete"))';

migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.add(new TextField({ name: "role", max: 30 }));
  app.save(users);
  users.listRule = `id = @request.auth.id || (${owner})`;
  users.viewRule = users.listRule;
  // pierwsze konto bez logowania, kolejne tylko właściciel
  users.createRule =
    `(@collection.users.id ?= "" && @request.body.role:isset = false) || (${owner})`;
  // swojej roli nikt nie zmienia, więc właściciel nie odbierze sobie dostępu
  users.updateRule =
    `(id = @request.auth.id && @request.body.role:isset = false) || (${owner} && id != @request.auth.id)`;
  users.authRule = 'role != "blocked"';
  app.save(users);

  // nazw ról wbudowanych nie można nadać uprawnień
  const custom = `${owner} && @request.body.role != "owner" && ` +
    '@request.body.role != "viewer" && @request.body.role != "blocked"';
  app.save(new Collection({
    type: "base",
    name: "grants",
    listRule: active,
    viewRule: active,
    createRule: custom,
    updateRule: null,
    deleteRule: owner,
    fields: [
      { type: "text", name: "role", required: true, max: 30 },
      { type: "text", name: "kind", required: true, max: 20 },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_grants ON grants (role, kind)"],
  }));
  const grants = app.findCollectionByNameOrId("grants");
  for (const kind of work) {
    const row = new Record(grants);
    row.set("role", "worker");
    row.set("kind", kind);
    app.save(row);
  }

  const changes = app.findCollectionByNameOrId("changes");
  changes.listRule = active;
  changes.viewRule = active;
  changes.createRule =
    `${active} && @request.body.author = @request.auth.id && ((${owner}) || ` +
    `(${granted}))`;
  app.save(changes);

  const records = app.findCollectionByNameOrId("records");
  records.listRule = active;
  records.viewRule = active;
  app.save(records);

  const photos = app.findCollectionByNameOrId("photos");
  photos.listRule = active;
  photos.viewRule = active;
  photos.createRule = `${active} && @request.auth.role != "viewer"`;
  photos.deleteRule = owner;
  app.save(photos);
}, (app) => {
  app.delete(app.findCollectionByNameOrId("grants"));
  const users = app.findCollectionByNameOrId("users");
  users.listRule = "id = @request.auth.id";
  users.viewRule = "id = @request.auth.id";
  users.createRule = '@collection.users.id ?= ""';
  users.updateRule = "id = @request.auth.id";
  users.authRule = "";
  users.fields.removeByName("role");
  app.save(users);
  const changes = app.findCollectionByNameOrId("changes");
  changes.listRule = user;
  changes.viewRule = user;
  changes.createRule = `${user} && @request.body.author = @request.auth.id`;
  app.save(changes);
  const records = app.findCollectionByNameOrId("records");
  records.listRule = user;
  records.viewRule = user;
  app.save(records);
  const photos = app.findCollectionByNameOrId("photos");
  photos.listRule = user;
  photos.viewRule = user;
  photos.createRule = user;
  photos.deleteRule = user;
  app.save(photos);
});
