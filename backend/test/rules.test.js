import { after, before, test } from 'node:test';
import { readFile } from 'node:fs/promises';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-aviso-campus',
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(doc(db, 'profiles/rules-ana'), { displayName: 'Ana', role: 'user' }),
      setDoc(doc(db, 'profiles/rules-bruno'), { displayName: 'Bruno', role: 'user' }),
      setDoc(doc(db, 'profiles/rules-admin'), { displayName: 'Admin', role: 'admin' }),
      setDoc(doc(db, 'profiles/rules-ana/inbox/test-message'), { title: 'Privado' }),
    ]);
  });
});
after(async () => env?.cleanup());

test('an authenticated user creates and edits only permitted profile fields', async () => {
  const db = env.authenticatedContext('rules-nueva').firestore();
  const ref = doc(db, 'profiles/rules-nueva');
  await assertFails(setDoc(ref, { displayName: 'Nueva', role: 'admin' }));
  await assertFails(setDoc(ref, { displayName: '  ', role: 'user' }));
  await assertSucceeds(setDoc(ref, { displayName: 'Nueva', role: 'user' }));
  await assertSucceeds(getDoc(ref));
  await assertSucceeds(updateDoc(ref, { displayName: 'Nombre actualizado' }));
  await assertFails(updateDoc(ref, { role: 'admin' }));
  await assertFails(updateDoc(ref, { email: 'extra@example.test' }));
});

test('cross-account profile access and directory enumeration are denied', async () => {
  const db = env.authenticatedContext('rules-ana').firestore();
  const admin = env.authenticatedContext('rules-admin').firestore();
  const publicDb = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, 'profiles/rules-bruno')));
  await assertFails(updateDoc(doc(db, 'profiles/rules-bruno'), { displayName: 'Otro nombre' }));
  await assertFails(getDocs(collection(db, 'profiles')));
  await assertFails(getDoc(doc(admin, 'profiles/rules-bruno')));
  await assertFails(getDoc(doc(publicDb, 'profiles/rules-ana')));
});

test('history belongs to its recipient; clients cannot write history or devices', async () => {
  const ana = env.authenticatedContext('rules-ana').firestore();
  const bruno = env.authenticatedContext('rules-bruno').firestore();
  const admin = env.authenticatedContext('rules-admin').firestore();
  await assertSucceeds(getDocs(collection(ana, 'profiles/rules-ana/inbox')));
  await assertFails(getDoc(doc(bruno, 'profiles/rules-ana/inbox/test-message')));
  await assertFails(getDocs(collection(admin, 'profiles/rules-ana/inbox')));
  await assertFails(setDoc(doc(ana, 'profiles/rules-ana/inbox/injected'), { title: 'Prueba' }));
  await assertFails(getDocs(collection(admin, 'dispatches')));
  await assertFails(setDoc(doc(ana, 'devices/private'), { uid: 'rules-ana' }));
});
