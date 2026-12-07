'use strict';

// The only things the player page may do with the app: receive commands,
// and send reports. It has no access to Node, files or the network beyond
// what its content security policy allows (SoundCloud's widget).

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('glp', {
  onCommand(callback) {
    ipcRenderer.on('player:command', (_event, command) => callback(command));
  },
  send(message) {
    ipcRenderer.send('player:event', message);
  },
});
