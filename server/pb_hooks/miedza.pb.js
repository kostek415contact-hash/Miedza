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
  if (!["status", "backup", "restart", "update", "system", "restore"].includes(name)) {
    throw new NotFoundError();
  }
  let arg = "";
  if (name === "restore") {
    arg = String(e.requestInfo().body.file || "");
    if (!/^(daily|weekly|monthly)\/miedza-[0-9W-]+\.tar\.gz$/.test(arg)) {
      throw new BadRequestError("file");
    }
  }
  try {
    $os.writeFile(`${e.app.dataDir()}/../panel/do/${name}`, arg, 0o600);
  } catch (_) {
    throw new NotFoundError("panel");
  }
  return e.json(202, {});
}, $apis.requireAuth("users"));
