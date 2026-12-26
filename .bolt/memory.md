# Project memory

## Product intent & audience

- User is building a grocery/e-commerce app in Vite + React, aiming to fully mirror the reference site https://alamri.app/ (customer side and admin dashboard) — including its largest and smallest features. Reference site could not be fetched; external search suggests it's "مركز العامري" hypermarket / "العامري إكسبريس" online grocery store in Oman (produce, bakery, home delivery).
- Existing project "متجر الأغبري" already covers: storefront, cart, orders, offers, full admin panel (products, inventory, finances, customers, invoices), notifications, Arabic RTL UI.
- User expects fast, effective, real completion — work autonomously, deliver, avoid long back-and-forth.

## Brand personality & voice

- Arabic-first product; conversational Egyptian/Gulf-flavored tone acceptable in chat, app UI in Arabic RTL.

## Visual design & UX direction

- RTL Arabic layout throughout (customer + admin).
- Typical hypermarket app patterns to match: category browsing, product cards, offers/banners, cart & checkout, order tracking, home delivery flow.

## Decisions, constraints & rationale

- `.bolt/prompt` not present this turn; treat it as the authoritative source once it exists.
- Reference site inaccessible via fetch — must replicate feature-wise from search evidence rather than pixel-for-pixel copying.
- Keep authentication requirements only (no credentials/tokens in memory).

## Open questions & assumptions

- Assumption: reference is a grocery/hypermarket e-commerce app in Oman; unconfirmed (site fetch failed).
- Unresolved: exact visual details, feature list, and scope of the admin panel of alamri.app — may need user-provided screenshots or descriptions to match precisely.