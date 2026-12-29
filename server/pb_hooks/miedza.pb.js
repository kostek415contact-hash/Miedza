/// <reference path="../pb_data/types.d.ts" />
// Panel serwera dla właściciela. Serwer nie uruchamia żadnych poleceń: czyta
// stan zapisany przez usługę roota i zostawia jej prośbę o jedną z kilku rzeczy
// (tools/serwer-panel.sh). Każda funkcja ma własne środowisko, stąd powtórki.
routerAdd("GET", "/api/miedza/status", (e) => {
  const role = e.auth.getString("role");
  if (role !== "" && role !== "owner") throw new ForbiddenError();
  let state;
  try {
    state = JSON.parse(toString($os.readFile(`${e.app.dataDir()}/../panel/status.json`)));
  } catch (_) {
    return e.json(200, { panel: false });
  }
  state.panel = true;
  return e.json(200, state);
}, $apis.requireAuth("users"));

routerAdd("POST", "/api/miedza/action/{name}", (e) => {
  const role = e.auth.getString("role");
  if (role !== "" && role !== "owner") throw new ForbiddenError();
  const name = e.request.pathValue("name");
  if (!["status", "backup", "restart", "update", "system", "restore", "pocketbase", "undo", "keep", "nightly", "snapshot"].includes(name)) {
    throw new NotFoundError();
  }
  let arg = "";
  if (name === "restore") {
    arg = String(e.requestInfo().body.file || "");
    if (!/^(daily|weekly|monthly|before|wipe)\/miedza-[0-9W-]+\.tar\.gz$/.test(arg)) {
      throw new BadRequestError("file");
    }
  }
  if (name === "keep" || name === "nightly") {
    arg = String(e.requestInfo().body.value || "");
    const allowed = name === "keep" ? /^(7|14|30)$/ : /^(on|off)$/;
    if (!allowed.test(arg)) throw new BadRequestError("value");
  }
  // starszy panel nie zna nowych próśb
  if (["pocketbase", "undo", "keep", "nightly", "snapshot"].includes(name)) {
    let state = {};
    try {
      state = JSON.parse(toString($os.readFile(`${e.app.dataDir()}/../panel/status.json`)));
    } catch (_) {}
    if (!state.history) throw new NotFoundError("panel");
  }
  try {
    $os.writeFile(`${e.app.dataDir()}/../panel/do/${name}`, arg, 0o600);
  } catch (_) {
    throw new NotFoundError("panel");
  }
  return e.json(202, {});
}, $apis.requireAuth("users"));

// Czyszczenie bazy: tylko właściciel, z hasłem i tylko gdy przed chwilą
// powstała kopia. Konta, role i urządzenia zostają. Wpis w "wipes" mówi
// urządzeniom, że mają usunąć swoje dane i pobrać wszystko od nowa.
routerAdd("POST", "/api/miedza/wipe", (e) => {
  const role = e.auth.getString("role");
  if (role !== "" && role !== "owner") throw new ForbiddenError();
  const body = e.requestInfo().body;
  if (!e.auth.validatePassword(String(body.password || ""))) {
    throw new BadRequestError("password");
  }
  if (body.check) return e.json(200, {});
  let copies = [];
  try {
    copies = JSON.parse(toString($os.readFile(`${e.app.dataDir()}/../panel/status.json`))).backups;
  } catch (_) {}
  const now = Date.now() / 1000;
  if (!copies.some((b) => String(b.file).startsWith("wipe/") && now - b.time < 900)) {
    throw new ApiError(409, "copy", null);
  }
  e.app.runInTransaction((tx) => {
    for (const name of ["changes", "records", "photos"]) {
      for (const r of tx.findAllRecords(name)) tx.delete(r);
    }
    const mark = new Record(tx.findCollectionByNameOrId("wipes"));
    mark.set("author", e.auth.id);
    tx.save(mark);
  });
  return e.json(200, {});
}, $apis.requireAuth("users"));
