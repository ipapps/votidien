// The deletion page. It asks the server for a one-time challenge, gives it to
// Google as the nonce of the sign-in, then sends the token and the challenge
// to /v1/erasure. Nothing is stored in the browser.
'use strict';

const page = document.getElementById('erasure');
const signIn = document.getElementById('sign-in');
const confirmBox = document.getElementById('confirm');
const eraseButton = document.getElementById('erase');
const statusLine = document.getElementById('status');

const errors = {
  invalid_challenge: 'Le délai est dépassé. Rechargez la page pour recommencer.',
  invalid_token: "La connexion avec Google n'a pas pu être vérifiée. Rechargez la page pour recommencer.",
  too_many_requests: 'Trop de demandes depuis votre connexion. Réessayez dans une minute.',
  unavailable: 'Le service est momentanément indisponible. Réessayez plus tard.',
};

let signedIn = null;

function say(text) {
  statusLine.textContent = text;
}

async function newChallenge() {
  const response = await fetch('/v1/auth/challenge', { method: 'POST' });
  if (!response.ok) {
    throw new Error('challenge');
  }
  return (await response.json()).challenge;
}

async function erase() {
  eraseButton.disabled = true;
  say('Effacement en cours…');
  try {
    const response = await fetch('/v1/erasure', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        provider: 'google',
        idToken: signedIn.token,
        challenge: signedIn.challenge,
      }),
    });
    if (response.status === 204) {
      confirmBox.hidden = true;
      say("C'est fait\u202f: votre compte et tous vos votes sont effacés.");
      return;
    }
    const answer = await response.json().catch(() => ({}));
    say(errors[answer.error] ?? "L'effacement a échoué. Réessayez plus tard.");
  } catch {
    say('Impossible de joindre le serveur. Vérifiez votre connexion et réessayez.');
    eraseButton.disabled = false;
  }
}

async function start() {
  let challenge;
  try {
    challenge = await newChallenge();
  } catch {
    say('Impossible de joindre le serveur. Rechargez la page pour recommencer.');
    return;
  }
  google.accounts.id.initialize({
    client_id: page.dataset.clientId,
    nonce: challenge,
    ux_mode: 'popup',
    callback: (answer) => {
      signedIn = { token: answer.credential, challenge };
      signIn.hidden = true;
      confirmBox.hidden = false;
      say('');
    },
  });
  google.accounts.id.renderButton(document.getElementById('google'), {
    type: 'standard',
    theme: 'outline',
    size: 'large',
    text: 'signin_with',
    shape: 'pill',
    locale: 'fr',
  });
}

eraseButton.addEventListener('click', erase);
// Google calls this once its library has loaded.
window.onGoogleLibraryLoad = start;
