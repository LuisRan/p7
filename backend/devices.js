import { FieldValue } from 'firebase-admin/firestore';
import { hash } from './notice-contract.js';

export async function linkDevice(db, installation, uid, token, platform) {
  const device = db.collection('devices').doc(installation);
  const tokens = db.collection('tokenOwners');
  const owner = tokens.doc(hash(token));
  await db.runTransaction(async (tx) => {
    const current = (await tx.get(device)).data();
    const existing = (await tx.get(owner)).data();
    const previousOwner = current?.token && tokens.doc(hash(current.token));
    const previous = previousOwner && (await tx.get(previousOwner)).data();

    if (previousOwner && previousOwner.id !== owner.id && previous?.installation === installation) {
      tx.delete(previousOwner);
    }
    if (existing && existing.installation !== installation) {
      tx.delete(db.collection('devices').doc(existing.installation));
    }
    tx.set(device, { uid, token, platform, updatedAt: FieldValue.serverTimestamp() });
    tx.set(owner, { installation, uid });
  });
}

export async function unlinkDevice(db, installation, uid) {
  const device = db.collection('devices').doc(installation);
  await db.runTransaction(async (tx) => {
    const current = (await tx.get(device)).data();
    if (current?.uid !== uid) return;
    const owner = db.collection('tokenOwners').doc(hash(current.token));
    const binding = (await tx.get(owner)).data();
    if (binding?.installation === installation) tx.delete(owner);
    tx.delete(device);
  });
}
