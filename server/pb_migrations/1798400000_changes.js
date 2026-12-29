/// <reference path="../pb_data/types.d.ts" />
// Synchronizacja CRDT: serwer tylko dopisuje zmiany. Stare wpisy zostają do
// odczytu (aplikacja przenosi je raz), ale starsza wersja nic już nie zapisze.
// Do tego paczki zapisów i limit prób logowania.
migrate((app) => {
  const logged = '@request.auth.collectionName = "users"';
  app.save(new Collection({
    type: "base",
    name: "changes",
    listRule: logged,
    viewRule: logged,
    createRule: `${logged} && @request.body.author = @request.auth.id`,
    updateRule: null,
    deleteRule: null,
    fields: [
      { type: "text", name: "cid", required: true, max: 64 },
      { type: "text", name: "kind", required: true, max: 20 },
      { type: "text", name: "rid", required: true, max: 64 },
      { type: "text", name: "hlc", required: true, max: 64 },
      { type: "text", name: "device", required: true, max: 64 },
      { type: "json", name: "ops", maxSize: 1000000 },
      { type: "text", name: "author", required: true, max: 64 },
      { type: "autodate", name: "created", onCreate: true },
    ],
    indexes: [
      "CREATE UNIQUE INDEX idx_changes_cid ON changes (cid)",
      "CREATE INDEX idx_changes_created ON changes (created, id)",
    ],
  }));

  const records = app.findCollectionByNameOrId("records");
  records.createRule = null;
  records.updateRule = null;
  app.save(records);

  const settings = app.settings();
  settings.batch.enabled = true;
  settings.batch.maxRequests = 50;
  settings.rateLimits.enabled = true;
  settings.rateLimits.rules = [
    { label: "users:authWithPassword", maxRequests: 10, duration: 60 },
  ];
  app.save(settings);
}, (app) => {
  app.delete(app.findCollectionByNameOrId("changes"));
  const logged = '@request.auth.collectionName = "users"';
  const records = app.findCollectionByNameOrId("records");
  records.createRule = `${logged} && @request.body.rev = 1`;
  records.updateRule = `${logged} && @request.body.rev:isset = true && @request.body.rev > rev && @request.body.kind:isset = false && @request.body.rid:isset = false`;
  app.save(records);
});
