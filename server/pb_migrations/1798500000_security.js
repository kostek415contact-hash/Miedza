/// <reference path="../pb_data/types.d.ts" />
// Nowe hasła mają co najmniej 15 znaków (stare nadal działają) i lista
// urządzeń, które się synchronizują.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.getByName("password").min = 15;
  // only the own account; a new password needs the old one (PocketBase checks)
  users.updateRule = "id = @request.auth.id";
  app.save(users);

  const mine = '@request.auth.id != "" && author = @request.auth.id';
  app.save(new Collection({
    type: "base",
    name: "devices",
    listRule: mine,
    viewRule: mine,
    createRule: '@request.auth.id != "" && @request.body.author = @request.auth.id',
    updateRule: mine,
    deleteRule: mine,
    fields: [
      { type: "text", name: "device", required: true },
      { type: "text", name: "name" },
      { type: "text", name: "seen" },
      { type: "relation", name: "author", collectionId: users.id, maxSelect: 1, required: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_devices ON devices (author, device)"],
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("devices"));
  const users = app.findCollectionByNameOrId("users");
  users.fields.getByName("password").min = 8;
  users.updateRule = null;
  app.save(users);
});
