'use strict';

// The only things the video page may do with the app: receive commands,
// and send reports. It has no access to Node, files or the network beyond
// what its content security policy allows (YouTube's embedded player).

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('glp', {
  onCommand(callback) {
    ipcRenderer.on('video:command', (_event, command) => callback(command));
  },
  send(message) {
    ipcRenderer.send('video:event', message);
  },
});
