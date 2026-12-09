import { createHash } from 'node:crypto';

export const hash = (value) => createHash('sha256').update(value).digest('hex');
export const validKey = (value) =>
  typeof value === 'string' && /^[a-f0-9]{32}$/.test(value);
const validUid = (value) =>
  typeof value === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(value);

export class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function parseNotice(input) {
  const { title, body, audience, recipients } = input ?? {};
  if (typeof title !== 'string' || !title.trim() || title.trim().length > 80 ||
      typeof body !== 'string' || !body.trim() || body.trim().length > 500 ||
      !['selected', 'all'].includes(audience) ||
      !Array.isArray(recipients) || recipients.length > 100 ||
      !recipients.every(validUid) ||
      (audience === 'selected' ? recipients.length === 0 : recipients.length !== 0)) {
    throw new HttpError(400, 'Aviso o destinatarios inválidos.');
  }
  return {
    title: title.trim(),
    body: body.trim(),
    audience,
    recipients: [...new Set(recipients)].sort(),
  };
}

export function resolveRecipients(notice, profiles) {
  const eligible = new Set(profiles.filter(({ role }) =>
    role === 'user' || role === 'admin').map(({ uid }) => uid));
  if (notice.audience === 'selected' && notice.recipients.some((uid) => !eligible.has(uid))) {
    throw new HttpError(400, 'Hay destinatarios fuera del entorno autorizado.');
  }
  const selected = notice.audience === 'all' ? [...eligible].sort() : notice.recipients;
  if (!selected.length || selected.length > 100) {
    throw new HttpError(400, 'El envío debe incluir entre 1 y 100 cuentas.');
  }
  return selected;
}
