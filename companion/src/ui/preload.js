'use strict';

// The app window's only way to the app: it is told what to show, and sends
// the name of a button that was pressed.

const { contextBridge, ipcRenderer } = require('electron');

const ACTIONS = new Set([
  'hello',
  'chooseGame',
  'installAddon',
  'installHelpers',
  'toggleSignIn',
  'showPlayer',
  'masterVolume',
  'checkUpdates',
  'installUpdate',
  'finishSetup',
  'restartSetup',
  'startWithWindows',
]);

contextBridge.exposeInMainWorld('statusApi', {
  onView(callback) {
    ipcRenderer.on('status:view', (_event, view) => callback(view));
  },
  action(name, value) {
    if (ACTIONS.has(name)) {
      ipcRenderer.send('status:action', name, value);
    }
  },
});
