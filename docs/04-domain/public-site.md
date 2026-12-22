# Public site: requests, tracking and reviews

> Requirements: RF-TECH-92…97 (phase S2, after R2). Flow across the two projects: [castros-hub seq-lead-to-wo](https://github.com/castros-labs/castros-hub/blob/main/docs/04-flows/seq-lead-to-wo.md) · Decision: [ADR-0015](https://github.com/castros-labs/castros-hub/blob/main/docs/adr/0015-public-site-separate-project.md) · Pages: [castros-site](https://github.com/castros-labs/castros-site/tree/main/docs) · Vectors: `public-tracking.json`.

The site's data lives in a **second Firebase project**. The app opens it as a second Firebase app named `public`, signed in with the same Google account. No batch can span both projects, so every write there is repeatable.

**The site is never in the way of the bench.** If the public project is unreachable, everything in the WO works as usual and the site catches up later.

## Quote requests

Shown first in "Atenção" while the state is `received`, and kept in the list while `contacted`.

| Action | Effect |
|---|---|
| Responder | WhatsApp, call or e-mail, whichever the visitor chose, with a ready message. Asks "Marcar como contactado?" |
| Converter em WO | Opens the Receção wizard, filled in |
| Apagar | For spam or a request that went nowhere. Asks for confirmation |

Requests older than 90 days are deleted when the app opens.

### Conversion

| Request | Goes to |
|---|---|
| `name`, `phoneE164`, `email` | New client, or an existing one: the duplicate warning compares the phone, the e-mail and the name |
| `deviceCategory`, `brandModel` | New device (brand and model to be split by the owner), or one the client already has |
| `problem` | `reportedProblem` |
| `handover`, `locality` | WO notes ("Recolha em Localidade A") |
| `source`, `referredByName` | `referral`, only for a new client (table below) |

1. The owner checks the fields and confirms. A connection is needed, as it was to see the request.
2. One transaction in the private project creates the client, the device and `workOrders/{leadId}` with its final number. New documents **reuse the id of the request**.
3. Only after the server confirms, the request is deleted from the public project.

If step 3 fails, the request is still in the list. Converting it again finds `workOrders/{leadId}`, creates nothing, opens that WO and deletes the request.

| "Como nos conheceu?" (`lead.source`) | `client.referral.source` |
|---|---|
| `businessCard` | `businessCard` |
| `person` | `person` with the name; the owner can pick an existing client instead |
| `socialMedia`, `search`, `returning` | Same value |
| `other` | `site` |

`site` and `businessCard` can also be picked by hand for any client. Neither counts as "boca a boca".

## Tracking

`publicTracking/{id}` holds the state, the device type and the dates. `id = SHA-256("{woNumber}|{contact}")`, one document per contact of the client (phone, e-mail).

| Event | Write |
|---|---|
| The WO gets its final number | First write. A provisional WO is not on the site |
| Change of state, or of the warranty date | The whole document again, for each contact |
| The client's phone or e-mail changes | New documents, then the old ids are deleted |
| Client without phone and e-mail | Nothing: the WO cannot be tracked |
| WO deleted, or client anonymised | Documents deleted |
| 90 days after the warranty ends, or after delivery or closure without a warranty | Deleted when the app or the Hub opens |

Each of these events sets `publicTrackingPending` **in the same batch** as the change in the WO. The app then writes to the public project and clears the flag, only if the state is still the one it wrote. On start, and when the network returns, pending WOs are written again. Repeating a write changes nothing.

The ids written are kept in `publicTrackingIds`, because they cannot be worked out again once a contact is erased.

## Asking for a review

- Available on a **delivered** WO, once per WO: "Pedir avaliação", offered after delivery and in the WO summary.
- Creates a token of 22 random base64url characters, stores it in `reviewInvite` and writes `reviewInvites/{token}` with the device type and the month of delivery. No name or WO number.
- Opens WhatsApp or e-mail with the link `{PUBLIC_SITE_URL}/avaliar#{token}`. Sharing again reuses the same link.
- The app never shows whether the client answered, or what: moderation is in the Hub. It avoids asking a client again because the review was bad.
- A client is only asked by the owner's tap. There are no automatic messages.

## Privacy

What crosses to the public project is the device type, dates, the state and a hash. Names, contacts, faults, prices, serial numbers and unlock codes never do. Text that comes from a request is untrusted: size-checked by the contract and shown as plain text.
