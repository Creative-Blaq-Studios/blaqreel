// BlaqReel scene scripts in VS Code: the grammar colours a .reel file, and
// BlaqReel's own language server (`dart run blaq_reel lsp`, run in the app
// folder that depends on blaq_reel) gives problems, autocomplete, hover
// help and quick fixes. Install: `npm install` here, then run
// "Developer: Install Extension from Location…" and pick this folder.
const fs = require('fs');
const path = require('path');
const { workspace, window } = require('vscode');
const { LanguageClient } = require('vscode-languageclient/node');

let client;

/** The nearest folder at or above `dir` that has a pubspec.yaml. */
function appFolder(dir) {
  let d = dir;
  while (d && d !== path.dirname(d)) {
    if (fs.existsSync(path.join(d, 'pubspec.yaml'))) return d;
    d = path.dirname(d);
  }
  return undefined;
}

function activate(context) {
  const cfg = workspace.getConfiguration('blaqreel');
  const open = workspace.textDocuments.find((d) => d.languageId === 'blaqreel');
  const cwd =
    cfg.get('server.cwd') ||
    (open && appFolder(path.dirname(open.uri.fsPath))) ||
    (workspace.workspaceFolders && workspace.workspaceFolders[0].uri.fsPath);
  const run = {
    command: cfg.get('server.command', 'dart'),
    args: cfg.get('server.args', ['run', 'blaq_reel', 'lsp']),
    options: { cwd },
  };
  client = new LanguageClient(
    'blaqreel',
    'BlaqReel scene',
    { run, debug: run },
    { documentSelector: [{ language: 'blaqreel' }] },
  );
  client.start().catch((e) =>
    window.showErrorMessage(`BlaqReel's language server did not start: ${e}`),
  );
  context.subscriptions.push({ dispose: () => client && client.stop() });
}

function deactivate() {
  return client ? client.stop() : undefined;
}

module.exports = { activate, deactivate };
