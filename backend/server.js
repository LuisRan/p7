import { createApi } from './app.js';
import { openFirebase } from './firebase.js';

const port = Number(process.env.PORT ?? 8787);
const host = process.env.HOST ?? '127.0.0.1';
createApi(openFirebase()).listen(port, host, () => {
  console.log(`Aviso Campus API listening on ${host}:${port}`);
});
