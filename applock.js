// Meghna Marketing app lock: Face ID / fingerprint / Touch ID / Windows Hello
// using the device's own biometric check (WebAuthn). Nothing biometric ever
// leaves the device; the browser only says "verified" or "not verified".
(function () {
  function toB64(buf) {
    var s = '', b = new Uint8Array(buf);
    for (var i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
    return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }
  function fromB64(str) {
    str = str.replace(/-/g, '+').replace(/_/g, '/');
    while (str.length % 4) str += '=';
    var s = atob(str), b = new Uint8Array(s.length);
    for (var i = 0; i < s.length; i++) b[i] = s.charCodeAt(i);
    return b;
  }
  window.mmLock = {
    available: async function () {
      try {
        return !!(window.PublicKeyCredential &&
          await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable());
      } catch (e) { return false; }
    },
    register: async function (userId, name) {
      try {
        var cred = await navigator.credentials.create({ publicKey: {
          challenge: crypto.getRandomValues(new Uint8Array(32)),
          rp: { name: 'Meghna Marketing' },
          user: { id: new TextEncoder().encode(userId).slice(0, 64), name: name, displayName: name },
          pubKeyCredParams: [{ type: 'public-key', alg: -7 }, { type: 'public-key', alg: -257 }],
          authenticatorSelection: { authenticatorAttachment: 'platform', userVerification: 'required', residentKey: 'discouraged' },
          timeout: 60000, attestation: 'none'
        }});
        return cred ? toB64(cred.rawId) : '';
      } catch (e) { return ''; }
    },
    verify: async function (id) {
      try {
        var a = await navigator.credentials.get({ publicKey: {
          challenge: crypto.getRandomValues(new Uint8Array(32)),
          allowCredentials: [{ type: 'public-key', id: fromB64(id), transports: ['internal', 'hybrid'] }],
          userVerification: 'required', timeout: 60000
        }});
        return !!(a && a.response && (new Uint8Array(a.response.authenticatorData)[32] & 0x04));
      } catch (e) { return false; }
    }
  };
})();
