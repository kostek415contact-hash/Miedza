/// <reference path="../pb_data/types.d.ts" />
// Obok zdjęć serwer przyjmuje skany faktur (PDF) i nagrania notatek.
const images = ["image/jpeg", "image/png", "image/webp"];
const set = (app, types) => {
  const photos = app.findCollectionByNameOrId("photos");
  photos.fields.getByName("file").mimeTypes = types;
  app.save(photos);
};
migrate(
  (app) => set(app, images.concat([
    "application/pdf",
    "audio/mp4",
    "audio/x-m4a",
    "audio/aac",
    "video/mp4",
  ])),
  (app) => set(app, images),
);
