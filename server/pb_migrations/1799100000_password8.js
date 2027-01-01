/// <reference path="../pb_data/types.d.ts" />
// Nowe hasła mają co najmniej 8 znaków.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.getByName("password").min = 8;
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.fields.getByName("password").min = 15;
  app.save(users);
});
