import { createApi } from './app.js';
import { openFirebase } from './firebase.js';
import { seedDemo } from './seed.js';

const config = openFirebase();
if (process.argv.includes('--seed-demo')) await seedDemo(config);

const port = Number(process.env.PORT ?? 8787);
const host = process.env.HOST ?? '127.0.0.1';
createApi(config).listen(port, host, () => {
  console.log(`Aviso Campus API listening on ${host}:${port}`);
});
