/// <reference path="../pb_data/types.d.ts" />
// Pliki zdjęć. Opis zdjęcia jest w records, tutaj sam obraz.
migrate((app) => {
  const logged = '@request.auth.collectionName = "users"';
  app.save(new Collection({
    type: "base",
    name: "photos",
    listRule: logged,
    viewRule: logged,
    createRule: logged,
    updateRule: null,
    deleteRule: logged,
    fields: [
      { type: "text", name: "rid", required: true, max: 64 },
      {
        type: "file",
        name: "file",
        required: true,
        maxSelect: 1,
        maxSize: 20971520,
        mimeTypes: ["image/jpeg", "image/png", "image/webp"],
        protected: true,
      },
      { type: "autodate", name: "created", onCreate: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_photos_rid ON photos (rid)"],
  }));
}, (app) => {
  app.delete(app.findCollectionByNameOrId("photos"));
});
