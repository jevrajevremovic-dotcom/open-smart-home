// Forms, dialogs and messages, for the staff side and the clients' pages.
import { h, ApiError } from './dom.js';
import { t } from './i18n.js';

let signedOut = () => {};

/// What to do when the server says nobody is signed in any more.
export function onSignedOut(run) {
  signedOut = run;
}

export function toast(text) {
  const el = document.getElementById('toast');
  el.textContent = text;
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => { el.textContent = ''; }, 5000);
}

export function errorText(e) {
  if (e instanceof ApiError) {
    if ((e.status === 401 && e.code === 'signed_out') || e.code === 'totp_required') signedOut();
    const key = `error_${e.code}`;
    const s = t(key);
    return s === key ? t('error_generic') : s;
  }
  return t('error_generic');
}

export function field(label, input, hint) {
  return h('label', { class: 'field' }, label, input, hint ? h('span', { class: 'hint' }, hint) : null);
}

export function input(name, attrs = {}) {
  return h('input', { name, ...attrs });
}

export function formValues(form) {
  const out = {};
  for (const el of form.elements) {
    if (!el.name) continue;
    if (el.type === 'checkbox') { out[el.name] = el.checked; continue; }
    out[el.name] = el.type === 'number'
      ? (el.value === '' ? null : Number(el.value))
      : el.value;
  }
  return out;
}

/// A dialog with a form. [onSubmit] returns true to close; errors show in it.
export function formDialog(title, fields, { submit = t('save'), cancel = t('cancel'), danger = false, onSubmit }) {
  const error = h('p', { class: 'error', role: 'alert' });
  const dlg = h('dialog', { 'aria-label': title });
  const form = h('form', { class: 'stack', method: 'dialog' },
    h('h2', {}, title),
    fields,
    error,
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn text', onclick: () => dlg.close() }, cancel),
      h('button', { type: 'submit', class: `btn primary${danger ? ' danger' : ''}` }, submit)));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    error.textContent = '';
    const button = form.querySelector('[type=submit]');
    button.disabled = true;
    try {
      if (await onSubmit(formValues(form), error) !== false) dlg.close();
    } catch (e) {
      error.textContent = errorText(e);
    } finally {
      button.disabled = false;
    }
  });
  dlg.append(form);
  dlg.addEventListener('close', () => dlg.remove());
  document.body.append(dlg);
  dlg.showModal();
  return dlg;
}

export function confirmDialog(title, body, { submit, danger = false, onConfirm }) {
  return formDialog(title, [h('p', {}, body)], { submit, danger, onSubmit: onConfirm });
}

export function check(name, label, checked) {
  return h('label', { class: 'check' }, h('input', { type: 'checkbox', name, checked }), h('span', {}, label));
}
