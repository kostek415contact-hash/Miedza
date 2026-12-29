/// <reference path="../pb_data/types.d.ts" />
// Wersja aplikacji przy każdym urządzeniu i ślad po czyszczeniu bazy.
migrate((app) => {
  const devices = app.findCollectionByNameOrId("devices");
  devices.fields.add(new TextField({ name: "version" }));
  app.save(devices);

  const logged = '@request.auth.collectionName = "users"';
  app.save(new Collection({
    type: "base",
    name: "wipes",
    listRule: logged,
    viewRule: logged,
    createRule: null,
    updateRule: null,
    deleteRule: null,
    fields: [
      { type: "text", name: "author" },
      { type: "autodate", name: "created", onCreate: true },
    ],
  }));

  // zgadywanie hasła przy czyszczeniu ma ten sam limit co logowanie
  const settings = app.settings();
  settings.rateLimits.rules = [
    { label: "users:authWithPassword", maxRequests: 10, duration: 60 },
    { label: "/api/miedza/wipe", maxRequests: 10, duration: 60 },
  ];
  app.save(settings);
}, (app) => {
  app.delete(app.findCollectionByNameOrId("wipes"));
  const devices = app.findCollectionByNameOrId("devices");
  devices.fields.removeByName("version");
  app.save(devices);
});
