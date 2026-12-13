---
title: "Keys and Git: Why and How to Sign Your Commits and Use SSH Keys"
description: "A crash course in SSH keys, GPG keys, and physical security keys (YubiKeys)"
pubDatetime: 2026-11-30T10:55:13-08:00
modDatetime: 2026-12-21T07:56:03-08:00
tags:
  - technology
  - development
  - security
  - yubikey
  - git
  - github
  - configuration
---

> [!NOTE] Assumed Audience and Experience Level
>
> My experience level is _Medium_.
> I'm not a security researcher or cryptographer.
> My goal is to be reasonably secure
> while having a good developer experience,
> it isn't to create the perfect
> or most secure setup.
> The goal of this article is to explain
> why I made the choices I did,
> rather than being a guide or instruction manual.
> I keep learning new things whenever I think
> I've hopped down every possible rabbit hole,
> so if you find anything interesting,
> dig into it yourself and see if you can discover more!
>
> My assumed audience is familiar
> with using [git] or [jujutsu] as a [version control system]
> and using git forges like [Codeberg] or [GitHub].
> They haven't [signed their commits][commit signing]
> or used a physical security key like a [YubiKey] before,
> but they're curious about it.

![A signed commit on GitHub](@/assets/images/signed-commit.webp)

When poking around [GitHub] projects,
I've always seen [the Verified badge][GitHub verification]
as a symbol of the [cool kids][cool kid] club.
It never seemed easy or important enough for me
to get around to learning [GPG] though,
and generating [SSH keys] [for authentication][ssh forge auth]
was already fulfilling my
"magical incantations I have to do before coding" desire.

However, after I started $DAYJOB
which enforced [YubiKey] usage and [commit signing],
it was incredibly satisfying to ~know my commit authorship was secure~
finally have the green bubble on my commits,
and that gave me the footing to dive into understanding it.

I'll explain why I find commit signing
and SSH authentication important,
why I'm using security keys (in this case [YubiKeys][YubiKey]) to manage them,
and the choices I made and documentation I used in setting them up.
This article had massive scope creep
as I learned more about this space,
so I'll also bring up cool projects that I haven't personally used.

## Background

### What Are Keys?

Within this article, we'll be discussing [public-key cryptography].
The core idea is that you, the key owner, generate a public key and a private key.
The private key can be used to sign data
or prove you have ownership of the private key for authentication.
The public key can be used by anyone who
wants to check those signatures,
or authenticate that a request came from the private key.

As long as the private key remains accessible only to you,
creating signatures with the private key
that anyone can validate with your public key
is a secure way to put your approval onto something.

There are two main use cases for keys with git:
[authenticating yourself to a git forge](#authenticating-to-git-forges)
with an SSH key,
and [signing commits](#signing-commits) to prove the commit was authored
by someone with the private key.

### Where Should I Store Keys and Why?

You have a lot of options
and lots to explore!
There's no bad choices here.
I'd say your choice should be based on
what hardware you have access to,
and your [threat model].
I've ordered these with the mindset of
most accessible to least accessible.

#### File on Computer

This is the standard choice where you generate the private key
as a file on your computer,
typically guarded with a password or PIN.

This is the most convenient option,
as it doesn't require any specific hardware.
The file can also be easily backed up or transferred.
But because of this,
it's also easier for your private key to be stolen.
If your [threat model] includes an attacker
having access to your computer,
whether through physically interacting with it
or through the network,
it's simple for them to steal the private key file
since it's a regular file.
If the private key has a password/PIN (which you should do!)
the attacker would also need that to decrypt and use the private key,
so this isn't an insecure setup.
However, since we're assuming they have access to your computer,
the PIN could be learned by installing a [keylogger].

It's up to you to decide how realistic this threat is for your case
or if you want to use more inconvenient options to defend against it.

#### Password Manager

A private key should be guarded like a password,
and luckily modern password managers
([Bitwarden], [KeePassXC], etc.)
support generating, storing, and accessing SSH keys.
(Note that they don't support GPG keys, which we'll discuss later.)
This is a nice fit if this key is for your personal device
and you already use one of these password managers,
as it'll fit into your existing workflow.

Since the key is stored in your password manager,
it may be a less obvious place for an attacker to look for an SSH key.
The attacker would need your password manager's master password
to get access to your key.
I don't think it's inherently more or less secure
than the earlier File on Computer approach.

#### Trusted Platform Module (TPM)

If you have an older laptop,
this may ring a bell!
Having [a TPM is a system requirement for Windows 11][Windows 11 TPM],
which played a part in
relegating up to [400 million devices to e-waste][windows 10 ewaste].
Higher security standards can be a good and bad thing,
I don't know if the tradeoff here was worth it,
but the benefit is if you're using a modern enough laptop
you should have one!

> [!NOTE] Secure Enclave
>
> The TPM equivalent for Apple hardware is the [Secure Enclave].
> The Secure Enclave is not a TPM,
> but the enclave serves the same hardware purpose for this use case.

So what does a [TPM] do?
It's a separated hardware module that holds and manages private keys.
The rest of the computer can ask the TPM to sign data,
and the TPM can return the signature,
but it never leaks the private key itself.
TPM access for keys like this are typically protected by a password
or a biometric sensor, like Apple's Touch ID sensor.
Even if an attacker has access to your computer,
they cannot extract your private key,
since it can't leave the TPM.

Locking the key to the TPM can also be a negative -
if your key is only in the TPM and your computer's hardware fails,
the key is now inaccessible.
You should have a plan for what to do if your TPM dies
and you lose access to these credentials.

A way around this is to create the key outside of the TPM,
back it up somewhere safe (ideally a backup drive that's rarely online)
and then insert that key into the TPM.
This allows you to recover the key onto a different device,
but it also means the private key can be stolen via the backup.

A con of TPMs is since they're hardware,
current chips will not support newer algorithm families
like [post-quantum cryptography](#future-developments-post-quantum-cryptography).
TPMs can receive updates from vendors,
but these are largely to fix issues in existing features.
For an entirely new class of algorithms,
you shouldn't expect to receive an update to your TPM.
In this case,
you'll need to make the choice of
using a PQC key outside of hardware
where the private key is more vulnerable,
using a weaker class of algorithm for your keys,
or upgrading your hardware.
A new security key would be a cost-effective way to upgrade
rather than replacing an entire computer!

#### Hardware Security Key (YubiKey)

A hardware security key serves the same purpose as a TPM (for our use case),
but it's a separate device you plug into your computer.
This means you can unplug it to completely lock down access to the key,
or use the key with different devices instead of being locked to one.
Most security keys use USB,
and some also use NFC so they can be easily used with mobile devices.
The most common security key brand is [YubiKey],
but there are other brands like [NitroKey].

Another benefit of security keys is the touch sensor,
where the key will not authenticate until it is touched.
With touch enforcement required,
even if an attacker has remote control of your computer
and knows your PIN,
they _still_ cannot use the credential since they cannot touch the key.
This also has the nice psychological effect
of making you aware when you're performing an important action,
since you need to stop and touch the key.
TPMs protected by biometric sensors also enjoy this benefit.

Finally, the inherent joy of plugging in a "key"
to "start up" your computer cannot be understated.

A con of hardware physical keys
is that they're limited
by the cryptographic algorithms the hardware can support,
similar to TPMs.
[YubiKey firmware is not upgradable]
(which is a feature to limit the access attackers could have),
which means if there was a new algorithm family your key could handle,
there's no way to add support.
This means that you will need new YubiKeys
to support [post-quantum cryptography (PQC)](#future-developments-post-quantum-cryptography).
I think the protection of storing your private key in hardware
is currently worth the tradeoff of not supporting PQC yet,
but the tradeoff on this is quickly changing.

[NitroKey firmware is upgradable].
They make no promises that current keys will support PQC,
[but they do keep it in mind as a possibility][NitroKey 3 PCQ].
Keep in mind that buying a key that can be updated
does introduce an additional route for attackers to exploit
if they have physical access to the key.
This may or may not be a part of your [threat model].

It's best practice to have at least two security keys,
and to register both with working credentials.
This means if one is lost or broken,
you can still access your accounts with the backup.
Per the [3-2-1 backup rule],
it'd be best to have 3 keys with 1 offsite,
but this makes for a pretty annoying process
to update your offsite key when credentials need to change.
Make a recovery plan before tying important credentials
to these keys.

I'll primarily be talking about YubiKeys,
as that is what I have.
I have a [YubiKey 5C Nano]
that lives in my laptop,
and a [YubiKey 5C NFC]
on my keyring for my phone and other devices.

> [!NOTE] Passkeys
>
> This article is focused on git usage,
> but security keys can also be used
> as a secure [multifactor authentication][mfa] method
> or as a [passkey].
>
> Physical security keys are generally
> [one of the most secure options][yubico phishing]
> for MFA login.
> When registering a FIDO2 security key,
> the authentication is linked to the correct domain.
> This means that a FIDO2 security key
> will never give your `google.com` authentication
> to `evilgoogle.com`.
> This isn't true when receiving a text code
> or using a 6-digit authenticator,
> since nothing prevents you
> from typing in your [OTP] into `evilgoogle.com`
> if you're the target of a [phishing attack].
>
> On-device passkeys (i.e. a passkey on your iPhone) are also linked per domain,
> but they [may not be stored in a TPM][pass-ta-key].
> This doesn't make them unsafe,
> but there is a benefit to the YubiKey
> being a completely separate, removable device
> that never exposes the passkey to the operating system.

### Future Developments (Post-Quantum Cryptography)

The biggest shakeup coming to this world
is [post-quantum cryptography] (PQC),
cryptographic primitives that are resistant
to analysis by quantum computers.
As far as we publicly know,
[Q-Day] is not here yet.
However, the December 2026 [NSA advisory]
and [state-sponsored vagueposting][anthropic statement on PQC]
implies that the timeline for moving off of
RSA and elliptic-curve cryptography (including ECC and ed25519)
is sooner than expected.
(I wrapped up the first version of this article on November 30th,
so this was a fun December surprise :p )

For this use case
(authenticating via SSH
and signing git commits)…
unless you're being targeted by a nation-state actor,
you're going to be fine.
But be ready to migrate in the future!

The main concern, from my understanding, is
[harvest-now-decrypt-later][NSA advisory] attacks,
where traffic between computers can be captured
and held until the cryptography is broken
and the traffic can be decrypted.
So the tunnels that carry our encrypted internet traffic
need to be post quantum first,
then the focus can shift to authentication and signature support.
GitHub already supports
post-quantum SSH key exchange
([`sntrup761x25519-sha512`] in September 2025
and [`mlkem768x25519-sha256`] in October 2026)
which is the tunnel where keys are exchanged,
and you've likely been using it already.
They don't support
[post quantum SSH keys][GitHub PQC SSH key] yet,
but the keys themselves are not as urgent,
and support will come.
[Signature algorithms are in the same boat][openssh PCQ faq]:
PQC algorithms aren't ready yet,
they're not as urgent right now,
they will come.
Be ready to migrate [once support is ready][pqcc state of migration],
but the advisories are aimed more those who can update these systems
so everyone else can start using PQC.

At the same time,
you're here reading an article about cryptography,
so if you're anything like me you want to hurry up
and use the best keys possible right now!
Depending on your level of paranoia
and if you believe in [Filippo's reading of the warning][NSA advisory],
it seems like you should be using RSA-3072 or ECC P-384 as a stopgap.
I personally migrated my existing ed25519 keys
(which used a 256-bit elliptic curve)
to RSA-3072
with the idea of no harm, no foul.
I wanted to avoid ECC encryption,
but in hindsight if I were to do it again
I think I would've picked P-384 for the smaller signatures.

Once PQC algorithms are standardized and available,
we'll all need to migrate to them,
so be ready for a migration in the next few ~~years~~ months…? :)
[PQC YubiKeys] are in beta,
and once they're launched
and support for auth and signatures have landed
I plan on migrating.
As a YubiKey stopgap, look into [hybrid encryption] schemes
that allow you to use YubiKey hardware for classical cryptography
while using software for the post-quantum cryptography.
Software like [`yubikey-agent`] provide this.

In general, you'll want to check in every few ~~years~~ months…?
and see if your keys are following current standards.
Be prepared to rotate them to newer algorithm families.

## Authenticating to Git Forges

When pushing commits to your git forge like [Codeberg] or [GitHub],
you need to "show your ID" to the forge to prove who you are,
so the forge can verify that you have permissions to edit the repo.
In simpler words, this key lets you log in to the forge
to perform the git actions your user is permitted to do.

> [!NOTE] Who needs to know about this key?
>
> Note that this forge authentication isn't built into git commits.
> We can imagine it like the key to a cargo bay door.
> The only parties who needs to be aware of the key
> are you and the owner of the cargo bay.
> Having that key means that you are trusted to
> access this cargo bay,
> but says _nothing_ about the packages/commits
> you're bringing into the bay.

There are two common ways to authenticate to git forges:
HTTPS and SSH.
If you're connecting over HTTPS, you'll need to
[provide a username and password][HTTPS auth]
to perform git actions on your forge
(or, preferably, use a [git credential helper][gitcredentials]
like [`gh`][gh cred-helper] or [Git Credential Manager] to provide them for you).
If you connect to your forge over SSH,
you'll [create an SSH public and private key
and upload its public key to your forge](#creating-and-managing-ssh-keys).

### Why Use an SSH Key over HTTPS Credentials?

Personally, I use SSH keys over HTTPS credentials for a few reasons:

- An SSH key only permits git operations
  like pushing and pulling code,
  and doesn't permit GitHub operations
  like changing account settings.
  This better follows the [principle of least privilege].
  - `gh login auth`,
    which is necessary to use `gh` as a credential helper,
    gives `gh` broad scopes over your GitHub account,
    such as changing repo visibility and changing account settings.
    This is why you're able to do so much with `gh`,
    but you also can't disable features
    you don't want your session to have.
    I also dislike needing to remember to opt-in to [expiring tokens]
    for better security.
  - I believe OAuth authorization through [Git Credential Manager]
    also utilizes broad scopes.

- By generating an SSH key for each machine,
  I can revoke access for a specific machine by revoking its key.
  You could also achieve per-session management
  by using [Personal Access Tokens][PATs]
  with [Git Credential Manager].
  - At the moment, you [cannot track the number of `gh` sessions you have,
    or revoke only one `gh` session][gh session tracking],
    you must revoke all `gh` sessions at once by revoking the GitHub CLI app.
  - I believe this revoking limitation also applies
    to OAuth authorization with [Git Credential Manager].

- Finally, I'm using physical security keys,
  which can hold SSH keys but can't hold HTTPS credentials.
  - Security keys can be used as a passkey to log into forges on the web,
    but passkeys cannot be used for git operations.

### Why Not Use a GPG Key?

It's possible to use a PGP/GPG key as an SSH key.

> [!NOTE] PGP vs GPG
>
> [PGP] (OpenPGP) is an encryption standard.
> [GPG] is the most popular implementation of that encryption standard.
> I'll generally be saying GPG throughout this article,
> as GPG is the standard way to use PGP,
> but you can also use other PGP implementations like [Sequoia PGP].

The benefit of this is you'd only need to manage one key
to manage both git signing and SSH,
and get the [additional expiration and revocation features GPG keys have](#why-use-an-ssh-key-over-a-gpg-key).
However, SSH signing is
[better regarded from a cryptographic and security perspective](#why-use-an-ssh-key-over-a-gpg-key).
[Using an SSH key to sign your commits](#managing-ssh-keys-for-commit-signing)
seem to be a more common, easier one-key setup
versus using a GPG key for signing and authorizing,
so I recommend using an SSH key for everything.

> [!NOTE]- Tips for Using a GPG Key for SSH Authentication
>
> I found myself in a weird spot where I want to
> store a key in my YubiKey
> and [follow a reading of the NSA advisory that's sensible to me][NSA advisory]
> by avoiding 256-bit elliptic curves.
> [The builtin FIDO SSH key types use these curves](#on-a-security-key-yubikey),
> so I either needed to fall back to [PIV][PIV interface],
> which I'm unfamiliar with,
> or a GPG key, which I was more familiar with.
> I ended up using an RSA-3072 GPG key.
> Soon, I'd like to rotate to a PIV ECDSA P-384 key instead of using GPG.
> (Until I can get my hands on a [post-quantum cryptography YubiKey!](#future-developments-post-quantum-cryptography)).
>
> So I don't recommend this path anymore,
> but these are the steps I used to use my GPG key for SSH authentication.
> After [creating my key](#creating-and-managing-gpg-keys),
> these are the three things I needed to do:
>
> - [Enable `gpg-agent` and `SSH_AUTH_SOCK` at login][enable gpg-agent]
>   so SSH can access your keys
>   - If you're using [`home-manager`],
>     you can use `services.gpg-agent.enableSshSupport`!
> - Add the [`enable-ssh-support` option][gpg-agent ssh] to your `gpg-agent.conf`
>   - `services.gpg-agent.enableSshSupport` covers this too!
> - If you're not using a physical security key,
>   whose keys are always scanned for SSH access,
>   you must add the [`Use-for-ssh` `KEYATTR`][gpg-agent ssh]
>   to the keys you want to use for SSH
>   - I found the official docs to be weak here in explaining how to do this.
>     This [Stack Exchange thread][gpg for ssh] seemed useful.
>   - Older docs
>     (and, at time of writing, `home-manager`'s `services.gpg-agent.sshKeys`)
>     use an `sshcontrol` file.
>     The docs say that [`sshcontrol` is deprecated][gpg-agent ssh].
>
> You can get your public SSH key
> to upload to your forge
> using [`--export-ssh-key`][gpg export ssh].
>
> After testing that SSH worked,
> I ran [`ykman openpgp keys set-touch aut cached`][`ykman openpgp keys set-touch`]
> to test forcing touch for authentication.
> Once I validated _that_ worked,
> I ran [`ykman openpgp keys set-touch aut cached-fixed`][`ykman openpgp keys set-touch`]
> to enforce that no one can turn off touch without wiping the YubiKey.
> (I used `cached`
> to allow me to perform multiple SSH actions
> for a short window after touching.
> If you want to touch for every operation,
> use `on` and `fixed` instead,
> but I'd say try out `on` for a few days
> before fixing it to see how you like it.)

### Creating and Managing SSH Keys

> [!INFO] This is not a tutorial
>
> I'll largely be pointing to documentation I found useful,
> rather than a step-by-step guide.
> Documentation is more likely to be updated,
> and hopefully more useful!
> I will add notes to any choices I went against.
>
> I discussed the general pros and cons
> for each format [above](#where-should-i-store-keys-and-why),
> this section is focused on implementation.

The following sections will go over
how to create an SSH key to all the various
and store it.

Once created,
you'll upload your public key to your forge
([GitHub][GitHub add ssh key], [Codeberg][Codeberg add ssh key])
to associate it with your account,
and you're done!

#### File on Device

[`ssh-keygen`] is your friend for creating keys.
It's a long man page though,
so I've found the [Arch wiki SSH keys] page
to be a very helpful guide
in reminding me which options to use
and walking through key options.
Given the recent [NSA advisory][NSA advisory],
the `mldsa44-ed25519` key type would be
the post-quantum key type to pick if your git forge supports it.
It doesn't look like [many Git forges support it yet][GitHub PQC SSH key]
[since the key type was only added in October 2026][OpenSSH 10.6].
[RSA-3072 seems to be a reasonable stopgap until then][NSA advisory]
if you want to use the NSA's recommendation.

> [!TIP] Using Multiple SSH Keys/Identities
>
> Personally, when I used keys on my device,
> I preferred to create new key files for new servers
> instead of generating one key pair
> and using that for every server.
> You can specify which servers should use which keys
> in your [ssh configuration][arch ssh multi-key].
> I liked keeping track of which servers have access to which keys,
> it gave me the freedom to delete specialized keys,
> and it was easier to rotate a key since I only need to update one server.
>
> But from a security point of view,
> there's no difference between using multiple keys and one key.
> I kept the private keys in the same folder,
> so if an attacker could get one private key,
> they could get them all.
> Giving different keys different passwords
> would make this practice more secure,
> but also more difficult to use.

You should also consider setting up the [`ssh-agent`].
This allows you to type in the password for your SSH key once per session,
and then `ssh-agent` will cache the private key for future requests.
The agent isn't required if you don't mind typing in the password each time.
I'd normally want to keep my key locked,
but I also want to be smart about [alarm fatigue]
and not establish an autopilot response
of typing my password into prompts without thinking about it.
See if your operating system already runs `ssh-agent` for you by default,
many do!
If you need to get it running yourself,
the [Arch wiki][arch ssh-agent] is a great resource.

#### In a Password Manager

Many common password managers support
creating and managing SSH keys
and provide `ssh-agent` integration!
I haven't set this up myself,
but I'll link to their documentation:

- [KeePassXC ssh-agent]
- [Bitwarden ssh-agent]
- [Proton Pass ssh-agent]
- [1Password ssh-agent]

#### On a TPM

Similarly, I've never stored my keys on TPMs,
but I find the projects fascinating
since the TPM seems like such a magical black box to me.

At the time of writing,
[`ssh-tpm-keygen`] (for Linux)
and [Secretive] (for macOS)
seem to be the state of the art projects
for generating and storing SSH keys on TPMs/the Secure Enclave.

I'm not sure what the best Windows route is.
[`nCryptAgent`] seems like the closest Secretive alternative,
but it doesn't seem as widely used or supported right now.

When considering the key types that your TPM can generate,
you may want to read up
on the recent [post-quantum cryptography advisory](#future-developments-post-quantum-cryptography),
but also keep in mind it's a bit excessive to worry about it now :)

> [!INFO] Native macOS Support
>
> There are [cool][ssh native macOS post] [blogposts][ssh native macOS gist]
> about native support in macOS for generating keys in the Secure Enclave.
> I love using native solutions over third party apps,
> but there doesn't seem to be any official Apple documentation for doing this.
> If a macOS update can break the "native" solution,
> then I'm not benefiting from a native solution at all,
> and I'd rather use an application like [Secretive]
> to handle those issues for me.

#### On a Security Key (YubiKey)

Right now, you cannot generate a
[post-quantum or RSA FIDO2 SSH key on a YubiKey][ssh-keygen FIDO].
The only FIDO options are `ed25519-sk` and `ecdsa-sk`,
which are both 256-bit elliptic curve algorithms.
Depending on your paranoia about the December [NSA advisory],
you may want to avoid these algorithms for now.
Once post-quantum FIDO keys exist,
this will likely reclaim its throne
as the easiest route for YubiKey SSH keys.

> [!TIP]- How To Use an `ed25519-sk` Key
>
> When I was using an `ed25519-sk` key,
> I found the [YubiKey docs for creating `ed25519-sk` keys][YubiKey ssh]
> to be great!
> Here are some additional things I found useful:
>
> - The docs mention this, but to reiterate for my own future reference:
>   to get started on a new machine,
>   plug in the YubiKey and run [`ssh-keygen -K`].
>   This downloads a stub file that points towards your key.
>   I move the stub to my `~/.ssh` folder,
>   [add it to my configuration][arch ssh multi-key],
>   and I'm all set.
>
> - At the time of writing, macOS doesn't support `ed25519-sk` SSH keys.
>   The YubiKey docs mention this and recommend using Homebrew's OpenSSH.
>   I'd like to call attention to [`openssh-sk-provider`] as an alternative,
>   which adds a security key provider to macOS's built in SSH client
>   and is also installed by Homebrew.
>   I'm personally using [nixpkgs] OpenSSH, which also works.
>
> - I didn't use `verify-requried` due to
>   [this "agent refused operation" issue
>   where the `ssh-agent` can't prompt you for your pin][agent refused operation].
>   This means that I only need enter my PIN once per session,
>   but I'm always physically touch my key to perform SSH operations.
>   I personally like this flow better,
>   although if I wanted to look into using `verify-required`
>   I think [setting `SSH_ASKPASS`][SSH_ASKPASS]
>   would allow the agent to ask me for my PIN,
>   or I could disable `ssh-agent` entirely.
>   - Without `verify-required` and
>     with the ssh-agent,
>     I don't get a popup on my computer that SSH operations
>     are waiting for me to touch the YubiKey.
>     I need to observe that the key is flashing and touch it
>     for the SSH operation to continue.
>     It took me a little bit to get used to this,
>     since I could misdiagnose a stalled `git push`
>     as "wow, slow internet today"
>     and miss that the YubiKey is flashing.
>     Now, it's second nature to get ready to tap it
>     when I perform a `git push`.

In the interim,
the easiest way to use the safest SSH keys over a YubiKey
is [`yubikey-agent`].
With current YubiKeys, it allows you to
use [hybrid encryption],
where a signature from a classical key
and a post-quantum key are combined.
This means that both algorithms must be broken
for the key to become compromised.
`yubikey-agent` uses your YubiKey hardware for the classical key,
while a post-quantum key is stored on the YubiKey,
but extracted to your computer's memory
at signature time
since the YubiKey doesn't have hardware support
for post-quantum cryptography.
It uses the YubiKey's [PIV interface]
to store and access the SSH key.

> [!TIP]- Using the YubiKey PIV Interface Directly
>
> [`yubikey-agent`] will handle the underlying PIV details for you,
> but you can also use the PIV interface directly
> if you're curious
> or don't want to rely on `yubikey-agent`.
>
> Your YubiKey's firmware determines
> [which PIV algorithms it supports][PIV supported algorithms].
> For the time being, you want to use
> ECDSA P-384 or RSA-{3072,4096},
> until YubiKey 6 is released and you can use
> post-quantum algorithms.
>
> The documentation unfortunately seems a bit disjointed.
> You first need to generate a key
> and a self-signed certificate into your preferred PIV slot.
> This can be done in one step with the GUI [Yubico Authenticator],
> or with the CLI commands [`ykman piv {keys, certificates} generate`][ykman piv].
>
> If you prefer the CLI,
> the [YubiKey Developer's PIV] docs on key generation are useful,
> but you may want to map the `yubico-piv-tool` commands used to `ykman`
> [since `yubico-piv-tool` appears to be subsumed by `ykman`][pivtool].
> Once you have a key,
> the modern [YubiKey PIV for SSH] docs walk you through
> how to configure SSH.

The other option is to
[use a GPG key for SSH authentication instead](#why-not-use-a-gpg-key).
This is my current setup,
but I'd like to rotate to [`yubikey-agent`] in the near future
[to move off of PGP/GPG](#why-use-an-ssh-key-over-a-gpg-key).
The ideal scenario is
getting new hardware
with [post-quantum cryptography support](#future-developments-post-quantum-cryptography)
and going to a PQC FIDO2 key,
but that support isn't here yet.

## Signing Commits

While SSH authentication allows you to send git commits,
but doesn't say anything about the contents of the commits,
[commit signing] allows you to verify your commits as _yours_.

When you use git,
you must provide [an author name and email][git name].
Most importantly, you can put any name and email in here!
This makes sense for git,
as it's designed to be a distributed version control system.
This means there's no central point of trust
responsible for enforcing that you are who you say you are.
But as a consequence,
anyone can change their information to match someone else's
and have the commit appear to be authored by them.
For example, I'm pretty sure the real Linus Torvalds didn't
[commit this][Torvalds commit] to AmogOS.

So how can you trust the commit author is who they say they are?
A signed commit carries a signature from a key,
proving that whenever this commit was made,
the author had access to the private key.
_Anyone_ with the associated public key
can verify that the commit was signed by the corresponding private key.
Therefore, if someone

- Has your public key
  - Typically by checking the git forge or a [keyserver]

- Is confident the public key is _actually_ yours
  - As opposed to scenarios like someone compromising your git forge
    account and uploading their own key

- And is confident that no one else has access to your private key
  - As opposed to a private key and pin being stolen
    by a compromised machine or physical thief

A commit signed by that key is reasonable proof that you authored the commit.

The "Verified" badge on a commit at a git forge
means that commit has been signed by a public key
that the author uploaded to their git forge account.
This saves you the trouble of adding the author's key yourself,
but you must trust that the git forge and the author's account
haven't been compromised.
Verifying commits doesn't rely on git forges though!
As long as someone can download your public key
and your commits,
they can [import your key to their keyring][import key]
and [verify the commit signature][verify signature] themselves.

> [!NOTE] Your Forge's Key
>
> You may have noticed that actions you perform
> from your forge's web UI are marked as Verified.
> In this case, git commits or tags created by the forge
> are signed with the forge's keys.
>
> If you wish to verify these locally,
> you'll want to [import the forge's keys to your keyring][import key].
>
> GitHub documents [that they sign instance-originated commits][Github webflow signing],
> and [makes their public key available][GitHub public key].
>
> At the time of this writing,
> [Codeberg does not sign instance-originated commits][Codeberg doesn't sign].
> There's an interesting conversation in that thread
> about if this behavior is actually useful or [security theater],
> and the security requirements for a forge to be doing this.
> If your security model is such that
> every commit must be signed,
> you can merge branches locally and push
> rather than merging with the web UI.

### Why Use an SSH Key over a GPG Key?

I initially preferred GPG keys,
as they have better builtin revocation and expiration date features
compared to SSH keys.
However, and more notably,
[PGP seems to have a weaker cryptographic foundation and GPG has a weaker technical implementation][the PGP problem]
compared to OpenSSH,
and [cryptographers I trust recommend SSH signing instead][soatok PGP alternatives].
I also learned that [PGP] (the encryption scheme [GPG] implements)
is going through a complicated split
due to [post-quantum cryptography] right now.
I'm not qualified enough to voice an opinion on this,
but this [Privacy Guides discussion links to good resources][privacy guides PGP].
From my understanding,
GPG is implementing an alternative PGP specification called [LibrePGP]
instead of the IETF [OpenPGP][PGP] [RFC 9580] specification.
[Sequoia PGP] is a Rust OpenPGP implementation
which seems to be the largest PGP implementation
which follows OpenPGP.
[FreePG] maintains patches to bring GPG back in alignment with RFC 9580
which is used by several distros.

All of these implementation details are messy and
it makes me hesitant to want to adopt a PGP key,
knowing I could get locked into a specific implementation.
When all of this is on top
of the already weaker foundation of PGP,
it feels clear that SSH signing is the way to go here.
However, if you feel strongly about revocation and expiration features,
PGP is still an option!
Currently, if I wanted to use a PGP key,
I'd look into using [Sequoia PGP]
as [Red Hat has adopted it][red hat sequoia]
and I can't lie, I love a good Rust rewrite.

So, to make the case for PGP keys over SSH keys,
what is revocation and expiration
and how can you accomplish this with SSH keys?
Revoking a GPG key means that it is not valid for new signatures,
but signatures made in the past are still valid.
Let's say your YubiKey broke,
or you have a GPG key on an old computer you'll never use again.
By revoking the key,
signatures past the revocation date will not be trusted,
[but all your commits signed before this date are still valid][GitHub historic signatures].

The GitHub docs [briefly talk about GPG revocation][github gpg],
but I found this [instructional comment more useful][GitHub how to revoke].
To revoke a GPG key, you need to [generate a revocation certificate].
When you're ready to use it,
you add that revocation certificate [to your keyring][import key]
and then upload your now-revoked public key to your git forge
and any [keyservers][keyserver] you use.
Signatures created with the key after the revocation time
will not be valid.

> [!TIP] Generate a revocation certificate before you need it
>
> Note that generating a revocation certificate
> doesn't mean that you're using it yet!
> You can (and should) create a revocation certificate
> at key creation time,
> then store it somewhere secure and separate from your main computer.
> If the time comes where you've lost the key
> or otherwise don't have access to it,
> you can then upload the revocation certificate
> and render the key useless.
>
> Note that you should guard the revocation certificate
> similarly to a private key,
> since if an attacker gains access to it,
> they can render your key invalid.
> However, this is a less severe outcome
> than if they could steal a private key
> and sign data with it,
> so it's not as critical
> to use secure hardware to store a revocation certificate.

![A commit signed by a key that has since been revoked on GitHub](@/assets/images/revoked-commit.webp)

This "Revoked" bubble only appears if you upload
the newly revoked GPG public key back to your GitHub account.
If you only delete the key from your account,
the commit will show as verified with no Revoked warning
due to [GitHub persistent commit signature verification][GitHub commit records].
Regardless of if you upload the revocation or not though,
as long as you remove a key (GPG _or_ SSH) from your account,
it can't be used to verify future commits on the git forge.
This is good enough for me to be able to rely on SSH keys instead,
even though they don't have a formal revocation procedure
to inform other verifiers that your key is now revoked.

> [!NOTE]- You can revoke an SSH key for local verifiers, but it's weaker
>
> While GitHub only allows you to delete an SSH key to prevent future signatures,
> git itself has [`gpg.ssh.revocationFile`],
> which allows users to provide a list of SSH keys
> whose signatures should be marked as invalid.
> However, this revocation system does not account
> for the time of revocation.
> This means that it marks signatures created before
> the revocation time as invalid too.
>
> To revoke your SSH key for signatures,
> you'd need to tell everyone who validates your commits locally
> to add your key to their revocation file.
> (As compared to a GPG key,
> where you can upload your key revocation and others can download it.)

Expiration of keys is similar.
When creating a GPG key,
you can [set an expiration date]
where signatures after that date will be invalid.
I like this,
since it prevents old, forgotten keys from being valid forever.
To extend the expiration date,
you can use the [expire subcommand][set an expiration date]
and upload your key with the new expiration date
to the git forge and [keyservers][keyserver] you use.
SSH keys do not have a built-in equivalent to this.

> [!NOTE] X.509 Keys
>
> You can also [sign commits][commit signing] with [X.509 keys].
> I have no experience with them.
> My understanding is since they involve a
> [certificate authority],
> that they're most useful in enterprise
> and aren't as useful for an individual developer.
> I'd love to learn more if you have experience with them!
> [Sigstore]'s [`gitsign`] seems like an interesting project
> in this space.

### How Do I Share My Public Key?

Since anyone can verify your git commits by having your public key,
you want it to be as accessible as possible!
Your git forge may make your public keys accessible via API.

GitHub provides a
[`GET /users/{username}/ssh_signing_keys`][GitHub ssh keys] endpoint
to access any user's public SSH signing keys.
(Note that this endpoint is separate from the
`https://github.com/{username}.keys` URL
or the [`GET /users/{username}/keys`][GitHub auth ssh] endpoint,
which get SSH keys approved for _authorization_
rather than SSH keys approved for _signing_.)

For GPG, [GitHub's `GET /users/{username}/gpg_keys` endpoint][GitHub gpg keys]
allows you to see anyone's public GPG keys.
You could also upload your public keys to a [keyserver]
(for example, [keys.openpgp.org]),
make them available on a website,
tattoo them as a QR code,
or any other means.
I personally stick with uploading them to my git forge,
so I only have one place to update if I need to revoke a key.

You may find the GPG [web of trust] interesting
if you don't want to rely on a central server to host your public keys.
The central idea is you add your trusted friend's public keys,
and trust the keys that your friends trust.
As more people join the web,
more public keys are trusted
without relying on a single gatekeeper.
I like the idea of this decentralized system,
but the reality is
I always only uploaded my keys to my git forge
to not stress about
having to tell everyone I rotated my key
and to refresh their keyring.
Having one centralized place (in this case, my git forge)
to share my signing keys puts a lot of trust in one location,
but it also makes it easy to update a key,
since there's only one place to update.

### Managing SSH Keys for Commit Signing

You can follow the same steps
[from the earlier authentication section](#creating-and-managing-ssh-keys)
to create an SSH key.

> [!NOTE] You can use two keys!
> Note that you don't need to use the same SSH key for authentication
> as you do for signing!
> You can generate a new key to treat them as separate concerns.
> This could be relevant for privacy
> since you generally want your signing key to be public,
> and may not want your authentication key to be associated
> with your signing identity.
> For most scenarios though, there isn't much of a benefit in having separate keys.

Once you have your public key,
in your git configuration, set [`user.signingKey`] to your SSH key,
[`gpg.format`] to `ssh`,
and set [`commit.gpgSign`] and [`tag.gpgSign`] to true
to automatically sign commits and tags.

To check signatures locally, validators will need to add your public SSH key
to their git configuration's [`gpg.ssh.allowedSignersFile`][ssh allowed signers].
On your machines, you'll want to add your own keys.

### Creating and Managing GPG Keys

> [!WARNING] I recommend SSH keys over GPG keys
>
> I used to use GPG keys for commit signing,
> [but I now recommend SSH keys](#why-use-an-ssh-key-over-a-gpg-key).

> [!INFO] This is not a tutorial
>
> I'll largely be pointing to documentation I found useful,
> rather than a step-by-step guide.
> Documentation is more likely to be updated,
> and hopefully more useful!
> I will add notes to any choices I went against.
>
> I discussed the general pros and cons
> for each format [above](#where-should-i-store-keys-and-why),
> this section is focused on implementation.

#### File on Device

In my experience, [GPG] is an intimidating piece of software.
(If I need to use PGP in the future,
I think I'll check out [Sequoia PGP]!)
I greatly appreciate the [Arch Wiki's Usage section][arch GPG]
as a great basic tutorial on creating a key
and a showcase of basic commands.
Given the [NSA advisory] and your level of paranoia,
you may want to consider going with an RSA-3072 or ECC P-384 key
instead of the default ed25519 key
until [post-quantum keys are available](#future-developments-post-quantum-cryptography).
Avoiding ed25519
is based off a [subjective reading of the advisory][NSA advisory] though,
so make the choice that you're happiest with,
and keep in mind that worrying about this
for signatures is very preemptive :)

Once you've created a key, you need to tell git to use it.
In your git configuration, set [`user.signingKey`] to your key's fingerprint,
[`gpg.format`] to `openpgp`,
and set [`commit.gpgSign`] and [`tag.gpgSign`] to true
to automatically sign commits and tags.
You can verify signatures with [`git {log, show} --show-signature`][verify signature].

Finally, you'll want to
upload your public key to your git forge
([GitHub][GitHub upload GPG key], [Codeberg][Codeberg upload GPG key])
to associate it with your account.

> [!NOTE] `push.gpgSign`
>
> git also offers [`push.gpgSign`].
> My understanding is that commit signatures
> don't verify where you intended those commits to be.
> For example, if you write bad code intended for testing,
> but someone else pushes those signed commits to the `main` branch,
> your commit signature doesn't clarify that
> you never meant for that commit to be on `main`.
> Signing your push request clarifies
> where those commits were intended to go.
>
> The catch is that your git forge must support [`push.gpgSign`],
> and it doesn't seem like many do.
> GitHub offers an alternative in [push attribution][GitHub push attribution],
> and Codeberg has [an interesting thread discussing
> if it should add support][Codeberg push sign].

> [!TIP]- If you're using jujutsu
>
> [Jujutsu] has [great configuration for lazy commit signing][jj autosign]
> where it only signs commits when you push to a remote.
> This keeps it incredibly easy to modify changes
> while only locking in the signature when you're finished.
>
> You can use
> [`jj --config ui.show-cryptographic-signatures=true log`][jj verify]
> to verify signatures.

Similar to `ssh-agent`,
`gpg` offers a [`gpg-agent`].
This allows you to enter your PIN once,
and for the duration of the session the private key will be cached.
You can [enable it by adding it to your login shell invocation][enable gpg-agent].
The agent isn't required if you don't mind typing in the PIN on each use.

#### In a Password Manager

From what I can tell, at the time of writing,
none of the password managers natively support GPG keys or `gpg-agent`
in the same way that [they support SSH keys/`ssh-agent`](#in-a-password-manager).

Nothing is stopping you from
storing private keys as a secure note in your password manager,
but you'd still need to import the key to `gpg`.

#### On a TPM

I've never done this myself, but it seems pretty nice!
[GPG] offers a [`keytotpm`] command
which converts a key into a form that can only be read with that TPM.
They also have a [blog post detailing how to use it][gpg tpm post],
but note that it's from 2021 so details may have changed.

From what I can tell, there's no integration for macOS
to keep GPG keys in the Secure Enclave.
[Secretive (reasonably) isn't planning on supporting GPG keys][Secretive GPG].

#### On a Security Key (YubiKey)

YubiKey has good documentation for GPG keys
[on their support site][YubiKey PGP Support].
(There's also [documentation on their developers site][YubiKey Devs PGP],
but it seems to be the less maintained one
since it's using an RSA key size of 2048
while the support site recommends 4096.)
They both cover the same content,
but the developer site shows full OpenPGP terminal output
which is very appreciated.

Some notes:

- YubiKey's documentation creates an RSA key.
  [RSA-3072 is the minimum RSA key size recommended by the NSA][NSA advisory]
  as it currently provides [128 bits of security strength][NIST SP 800-57],
  you can choose to go up to a key size of 4096 if you'd like.
  [ECDSA P-384 is another NSA acceptable key type][NSA advisory]

- YubiKey's documentation recommends against generating a key on the YubiKey.
  This is because if you generate it on the YubiKey,
  you can't export and back up the private key,
  which prevents you from restoring the key if the YubiKey is stolen, lost, or broken.
  The reason you'd want to do this
  is that there's no backup for an attacker to steal,
  the key _cannot_ leave the YubiKey.
  So as long as no vulnerabilities are found
  in the YubiKey's firmware
  (or in the cryptographic algorithm),
  the private key cannot be stolen.
  It's a choice that's up to you!

- YubiKey's documentation also exports the master key to the device.
  This key allows you to make new subkeys
  and extend the expiry date.
  You could instead choose to create a sign only subkey
  and store that to the YubiKey,
  and export the master key elsewhere.
  This way, the YubiKey cannot renew itself,
  and you must import the master key from that backup
  to extend the YubiKey's signing permissions.
  This puts a higher bar on protecting the backup,
  and keeps your key off device,
  so it's another choice for you to make.
  Personally, if it's a key I'm backing up off-device anyways,
  I'll only put subkeys on the YubiKey.
  If you're generating the key on device,
  this isn't a choice to make,
  since the master key can't leave the YubiKey.

- To find and use the YubiKey on a new device,
  you must first [add the public key to that device's keyring][import key].
  I found this very scary when I plugged the YubiKey into a new computer
  and `gpg` said there were no keys!
  Once it has the public key,
  it will find the private key.
  You can get your public key [from anywhere you've uploaded it](#how-do-i-share-my-public-key).
  I personally keep my public keys
  in my nix repo and use [`home-manager`]'s `programs.gpg.publicKeys`
  option to import my public keys to my machines.

- By default, YubiKey GPG keys do not require touch to use,
  you are only prompted for your PIN.
  You can use [`ykman openpgp keys set-touch`]
  to change your settings and enforce touch.
  I've left it at the default,
  as I'm fine with signing not requiring touch,
  but enforcing touch when those signed commits
  are being pushed off of my machine.

[git]: https://git-scm.com/
[jujutsu]: https://www.jj-vcs.dev
[Codeberg]: https://codeberg.org/
[GitHub]: https://github.com/
[version control system]: https://en.wikipedia.org/wiki/Version_control
[YubiKey]: https://www.yubico.com/
[commit signing]: https://git-scm.com/book/en/v2/Git-Tools-Signing-Your-Work
[GitHub verification]: https://docs.github.com/en/authentication/managing-commit-signature-verification/about-commit-signature-verification
[cool kid]: https://en.wiktionary.org/wiki/cool_kid
[gpg]: https://www.gnupg.org/
[SSH keys]: https://man.openbsd.org/ssh#AUTHENTICATION
[ssh forge auth]: https://docs.github.com/en/authentication/connecting-to-github-with-ssh/generating-a-new-ssh-key-and-adding-it-to-the-ssh-agent
[GitHub add ssh key]: https://docs.github.com/en/authentication/connecting-to-github-with-ssh/adding-a-new-ssh-key-to-your-github-account
[Codeberg add ssh key]: https://docs.codeberg.org/security/ssh-key/
[HTTPS auth]: https://docs.github.com/en/get-started/git-basics/about-remote-repositories#cloning-with-https-urls
[gitcredentials]: https://git-scm.com/docs/gitcredentials
[gh cred-helper]: https://cli.github.com/manual/gh_auth_setup-git
[expiring tokens]: https://blog.github.com/changelog/2026-10-21-github-cli-opt-in-to-expiring-auto-refreshing-oauth-tokens/
[gh session tracking]: https://github.com/cli/cli/issues/11420
[PATs]: https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens
[principle of least privilege]: https://en.wikipedia.org/wiki/Principle_of_least_privilege
[Git Credential Manager]: https://github.com/git-ecosystem/git-credential-manager/tree/main
[keyserver]: https://en.wikipedia.org/wiki/Key_server_(cryptographic)
[keys.openpgp.org]: https://keys.openpgp.org/about/
[GitHub ssh keys]: https://docs.github.com/en/rest/users/ssh-signing-keys?apiVersion=2026-03-10#list-ssh-signing-keys-for-a-user
[GitHub gpg keys]: https://docs.github.com/en/rest/users/gpg-keys?apiVersion=2026-03-10#list-gpg-keys-for-a-user
[verify signature]: https://git-scm.com/docs/signature-format#_commit_signatures
[git name]: https://git-scm.com/docs/user-manual.html#telling-git-your-name
[Torvalds commit]: https://github.com/Amog-OS/AmogOS/commit/4f503a0b491434eba5e038e341c75e8e3122dc71
[web of trust]: https://en.wikipedia.org/wiki/Web_of_trust
[public-key cryptography]: https://en.wikipedia.org/wiki/Public-key_cryptography
[import key]: https://www.gnupg.org/gph/en/manual.html#AEN84
[SSH allowed signers]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-gpgsshallowedSignersFile
[GitHub auth SSH]: https://docs.github.com/en/rest/users/keys?apiVersion=2026-03-10#list-public-keys-for-a-user
[gpg for ssh]: https://security.stackexchange.com/q/276688
[gpg-agent ssh]: https://www.gnupg.org/documentation/manuals/gnupg/Agent-Options.html#option-_002d_002denable_002dssh_002dsupport
[gpg export ssh]: https://www.gnupg.org/documentation/manuals/gnupg/Operational-GPG-Commands.html#index-export_002dssh_002dkey
[enable gpg-agent]: https://www.gnupg.org/documentation/manuals/gnupg/Agent-Examples.html
[`home-manager`]: https://github.com/nix-community/home-manager
[X.509 keys]: https://en.wikipedia.org/wiki/X.509
[certificate authority]: https://en.wikipedia.org/wiki/Certificate_authority
[GitHub webflow signing]: https://docs.github.com/en/authentication/managing-commit-signature-verification/about-commit-signature-verification#statuses-with-vigilant-mode-enabled
[GitHub public key]: https://github.com/web-flow.gpg
[Codeberg doesn't sign]: https://codeberg.org/Codeberg/Community/issues/400
[`user.signingKey`]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-usersigningKey
[`gpg.format`]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-gpgformat
[`commit.gpgSign`]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-commitgpgSign
[`tag.gpgSign`]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-taggpgSign
[`push.gpgSign`]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-pushgpgSign
[codeberg push sign]: https://codeberg.org/forgejo/forgejo/issues/7963
[github push attribution]: https://blog.github.com/changelog/2026-10-12-push-attribution-public-preview/
[threat model]: https://www.privacyguides.org/en/basics/threat-modeling/
[TPM]: https://en.wikipedia.org/wiki/Trusted_Platform_Module
[Windows 11 TPM]: https://techcommunity.microsoft.com/blog/windows-itpro-blog/tpm-2-0-%e2%80%93-a-necessity-for-a-secure-and-future-proof-windows-11/4339066
[windows 10 ewaste]: https://www.404media.co/the-end-of-windows-10-support-is-an-e-waste-disaster-in-the-making/
[Secure Enclave]: https://support.apple.com/guide/security/the-secure-enclave-sec59b0b31ff/web
[keylogger]: https://en.wikipedia.org/wiki/Keylogger
[Nitrokey]: https://www.nitrokey.com/
[passkey]: https://www.passkeys.com/
[mfa]: https://en.wikipedia.org/wiki/Multi-factor_authentication
[yubico phishing]: https://www.yubico.com/resources/glossary/mfa-vs-2fa/
[OTP]: https://en.wikipedia.org/wiki/One-time_password
[phishing attack]: https://en.wikipedia.org/wiki/Phishing
[pass-ta-key]: https://arstechnica.com/security/2026/08/heres-why-the-new-pass-ta-key-attack-is-mostly-a-nothingburger/
[3-2-1 backup rule]: https://en.wikipedia.org/wiki/Backup#3-2-1_backup_rule
[YubiKey 5C Nano]: https://www.yubico.com/product/yubikey-5c-nano/
[YubiKey 5C NFC]: https://www.yubico.com/product/yubikey-5c-nfc/
[Bitwarden]: https://bitwarden.com/
[KeePassXC]: https://keepassxc.org/
[`ssh-keygen`]: https://man.openbsd.org/ssh-keygen
[Arch wiki SSH keys]: https://wiki.archlinux.org/title/SSH_keys
[arch ssh multi-key]: https://wiki.archlinux.org/title/SSH_keys#Managing_multiple_keys
[arch ssh-agent]: https://wiki.archlinux.org/title/SSH_keys#ssh-agent
[`ssh-agent`]: https://man.openbsd.org/ssh-agent.1
[alarm fatigue]: https://en.wikipedia.org/wiki/Alarm_fatigue
[KeePassXC ssh-agent]: https://keepassxc.org/docs/KeePassXC_UserGuide#_ssh_agent_integration
[Bitwarden ssh-agent]: https://bitwarden.com/help/ssh-agent/
[Proton Pass ssh-agent]: https://proton.me/support/ssh-agent
[1Password ssh-agent]: https://www.1password.dev/ssh/agent
[`ssh-tpm-keygen`]: https://github.com/Foxboron/ssh-tpm-agent
[Secretive]: https://github.com/maxgoedjen/secretive
[ssh native macOS post]: https://gatezh.com/posts/macos-secure-enclave-ssh-keys/
[ssh native macOS gist]: https://gist.github.com/arianvp/5f59f1783e3eaf1a2d4cd8e952bb4acf
[YubiKey ssh]: https://developers.yubico.com/SSH/Securing_SSH_with_FIDO2.html
[`openssh-sk-provider`]: https://formulae.brew.sh/formula/openssh-sk-provider
[nixpkgs]: https://github.com/nixos/nixpkgs
[agent refused operation]: https://wiki.archlinux.org/title/SSH_keys#agent_refused_operation
[SSH_ASKPASS]: https://man.openbsd.org/ssh-add#SSH_ASKPASS
[`ssh-keygen -K`]: https://man.openbsd.org/ssh-keygen.1#K
[github gpg]: https://docs.github.com/en/authentication/managing-commit-signature-verification/adding-a-gpg-key-to-your-github-account#about-addition-of-gpg-keys-to-your-account
[GitHub how to revoke]: https://github.com/orgs/community/discussions/108355
[set an expiration date]: https://www.gnupg.org/documentation/manuals/gnupg/OpenPGP-Key-Management.html#index-keyedit_003aexpire
[generate a revocation certificate]: https://www.gnupg.org/documentation/manuals/gnupg/OpenPGP-Key-Management.html#index-generate_002drevocation
[`gpg.ssh.revocationFile`]: https://git-scm.com/docs/git-config#Documentation/git-config.txt-gpgsshrevocationFile
[arch GPG]: https://wiki.archlinux.org/title/GnuPG#Usage
[jj autosign]: https://docs.jj-vcs.dev/latest/config/#automatically-signing-commits
[jj verify]: https://docs.jj-vcs.dev/latest/config/#commit-signature-verification
[GitHub historic signatures]: https://blog.github.com/changelog/2022-05-31-improved-verification-of-historic-git-commit-signatures/
[`keytotpm`]: https://www.gnupg.org/documentation/manuals/gnupg/OpenPGP-Key-Management.html#index-keyedit_003akeytotpm
[gpg tpm post]: https://gnupg.org/blog/20210315-using-tpm-with-gnupg-2.3.html
[Secretive GPG]: https://github.com/maxgoedjen/secretive/issues/63
[YubiKey PGP Support]: https://support.yubico.com/s/article/Using-Your-YubiKey-with-OpenPGP
[YubiKey Devs PGP]: https://developers.yubico.com/PGP/PGP_Walk-Through.html
[`ykman openpgp keys set-touch`]: https://docs.yubico.com/software/yubikey/tools/ykman/OpenPGP_Commands.html#ykman-openpgp-keys-set-touch-options-key-policy
[`gpg-agent`]: https://www.gnupg.org/documentation/manuals/gnupg/Invoking-GPG_002dAGENT.html
[post-quantum cryptography]: https://en.wikipedia.org/wiki/Post-quantum_cryptography
[pqc yubikeys]: https://www.yubico.com/pqc-beta-program/
[pqcc state of migration]: https://pqcc.org/learn-more/state-of-the-migration/
[q-day]: https://en.wikipedia.org/wiki/Quantum_threat
[GitHub upload GPG key]: https://docs.github.com/en/authentication/managing-commit-signature-verification/telling-git-about-your-signing-key
[Codeberg upload GPG key]: https://docs.codeberg.org/security/gpg-key/
[`nCryptAgent`]: https://github.com/unreality/nCryptAgent
[security theater]: https://en.wikipedia.org/wiki/Security_theater
[NSA advisory]: https://words.filippo.io/nsa-advisory/
[ssh-keygen FIDO]: https://man.openbsd.org/ssh-keygen.1#FIDO_AUTHENTICATOR
[OpenSSH 10.6]: https://www.openssh.org/txt/release-10.6
[Yubikey firmware is not upgradable]: https://support.yubico.com/s/article/YubiKey-firmware-is-not-upgradable
[anthropic statement on PQC]: https://www.anthropic.com/news/joint-statement-post-quantum-cryptography
[openssh PCQ faq]: https://www.openssh.org/pq.html
[NitroKey firmware is upgradable]: https://docs.nitrokey.com/nitrokeys/nitrokey3/firmware-update#downgrade-protection
[NitroKey 3 PCQ]: https://github.com/Nitrokey/nitrokey-3-firmware/issues/556#issuecomment-2505798209
[GitHub PQC SSH key]: https://github.com/orgs/community/discussions/214623
[YubiKey Developer's PIV]: https://developers.yubico.com/PIV/Guides/SSH_with_PIV_and_PKCS11.html
[ykman piv]: https://docs.yubico.com/software/yubikey/tools/ykman/PIV_Commands.html
[pivtool]: https://docs.yubico.com/software/yubikey/tools/pivtool/Introduction.html
[Yubico Authenticator]: https://www.yubico.com/products/yubico-authenticator/
[YubiKey PIV for SSH]: https://support.yubico.com/s/article/Using-the-YubiKey-PIV-application-for-SSH-authentication
[`sntrup761x25519-sha512`]: https://blog.github.com/engineering/platform-security/post-quantum-security-for-ssh-access-on-github/
[`mlkem768x25519-sha256`]: https://blog.github.com/changelog/2026-09-22-security-improvements-for-ssh/
[GitHub commit records]: https://docs.github.com/en/authentication/managing-commit-signature-verification/about-commit-signature-verification#records-persist-even-after-revocation-and-expiration
[Sigstore]: https://www.sigstore.dev/
[`gitsign`]: https://github.com/sigstore/gitsign
[the PGP problem]: https://www.latacora.com/blog/2019/07/16/the-pgp-problem/
[soatok PGP alternatives]: https://soatok.blog/2024/11/15/what-to-use-instead-of-pgp/
[Sequoia PGP]: https://sequoia-pgp.org/
[PGP]: https://en.wikipedia.org/wiki/OpenPGP
[LibrePGP]: https://librepgp.org/
[RFC 9580]: https://datatracker.ietf.org/doc/html/rfc9580
[FreePG]: https://freepg.org/about/
[Privacy Guides PGP]: https://discuss.privacyguides.net/t/replace-gnupg-with-sequoia-pgp-actively-warn-against-gnupg/38238
[red hat sequoia]: https://www.redhat.com/en/blog/updating-gpg-keys-for-fedora-and-rhel
[NIST SP 800-57]: https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-57pt1r5.pdf#%5B%7B%22num%22%3A196%2C%22gen%22%3A0%7D%2C%7B%22name%22%3A%22XYZ%22%7D%2C319%2C345%2C0%5D
[`yubikey-agent`]: https://github.com/FiloSottile/yubikey-agent#yubikey-agent
[hybrid encryption]: https://en.wikipedia.org/wiki/Post-quantum_cryptography#Hybrid_encryption
[PIV interface]: https://docs.yubico.com/hardware/yubikey/yk-tech-manual/yk5-apps-piv.html
[PIV supported algorithms]: https://docs.yubico.com/hardware/yubikey/yk-tech-manual/yk5-apps-piv.html
