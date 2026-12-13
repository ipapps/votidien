// The deletion page. It asks the server for a one-time challenge, gives it to
// Apple and Google as the nonce of the sign-in, then sends the token and the
// challenge to /v1/erasure. Nothing is stored in the browser.
'use strict';

const googleScript = 'https://accounts.google.com/gsi/client';
const appleScript =
  'https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/fr_FR/appleid.auth.js';
// The widest button that Google draws.
const googleMaxWidth = 400;

const page = document.getElementById('erasure');
const signIn = document.getElementById('sign-in');
const appleButton = document.getElementById('apple');
const confirmBox = document.getElementById('confirm');
const eraseButton = document.getElementById('erase');
const statusLine = document.getElementById('status');

const errors = {
  invalid_challenge: 'Le délai est dépassé. Rechargez la page pour recommencer.',
  invalid_token: "La connexion n'a pas pu être vérifiée. Rechargez la page pour recommencer.",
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
        provider: signedIn.provider,
        idToken: signedIn.idToken,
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

function addScript(url) {
  return new Promise((resolve, reject) => {
    const script = document.createElement('script');
    script.src = url;
    script.onload = resolve;
    script.onerror = reject;
    document.head.append(script);
  });
}

function signedInWith(provider, idToken, challenge) {
  signedIn = { provider, idToken, challenge };
  signIn.hidden = true;
  confirmBox.hidden = false;
  say('');
}

async function offerApple(challenge) {
  await addScript(appleScript);
  AppleID.auth.init({
    clientId: page.dataset.apple,
    scope: '',
    redirectURI: location.origin + location.pathname,
    nonce: challenge,
    usePopup: true,
  });
  appleButton.addEventListener('click', async () => {
    try {
      const answer = await AppleID.auth.signIn();
      signedInWith('apple', answer.authorization.id_token, challenge);
    } catch (refusal) {
      const gaveUp = ['popup_closed_by_user', 'user_cancelled_authorize'];
      say(gaveUp.includes(refusal?.error) ? '' : errors.invalid_token);
    }
  });
  appleButton.hidden = false;
}

async function offerGoogle(challenge) {
  await addScript(googleScript);
  google.accounts.id.initialize({
    client_id: page.dataset.google,
    nonce: challenge,
    ux_mode: 'popup',
    callback: (answer) => signedInWith('google', answer.credential, challenge),
  });
  google.accounts.id.renderButton(document.getElementById('google'), {
    type: 'standard',
    theme: 'outline',
    size: 'large',
    text: 'continue_with',
    shape: 'pill',
    logo_alignment: 'center',
    locale: 'fr',
    width: Math.min(googleMaxWidth, signIn.clientWidth),
  });
}

async function start() {
  let challenge;
  try {
    challenge = await newChallenge();
  } catch {
    say('Impossible de joindre le serveur. Rechargez la page pour recommencer.');
    return;
  }
  // A blocker that stops one of them leaves the other.
  const offers = await Promise.allSettled([offerApple(challenge), offerGoogle(challenge)]);
  if (offers.every((offer) => offer.status === 'rejected')) {
    say('Votre navigateur bloque la connexion avec Apple et Google.');
  }
}

eraseButton.addEventListener('click', erase);
start();
