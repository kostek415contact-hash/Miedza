/// <reference path="../pb_data/types.d.ts" />
// Pierwsze konto zakłada się w aplikacji: bez logowania, ale tylko dopóki na
// serwerze nie ma żadnego konta. Kolejne dodaje skrypt na serwerze.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = '@collection.users.id ?= ""';
  app.save(users);
}, (app) => {
  const users = app.findCollectionByNameOrId("users");
  users.createRule = null;
  app.save(users);
});
