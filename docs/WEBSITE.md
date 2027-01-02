# The website

`kaptajnkasper.net` is a WordPress site on Hetzner web hosting. It is not on the VM, and
nothing in this repo deploys it. It is edited through WordPress's own API.

**Changes are live at once: there is no dev or preprod.** Show the exact change and get a
yes before publishing.

## Access

The API is `https://kaptajnkasper.net/wp-json/wp/v2/`. Claude sessions log in with an
application password, saved as a network secret in the cloud environment. It is added to
requests automatically, so send no login yourself. Never put it in git or in a chat.

Check that it works: `curl https://kaptajnkasper.net/wp-json/wp/v2/users/me`

To stop access, revoke the application password on the user's profile in WordPress.

## Where things are

| What | API path |
|---|---|
| Front page, in Danish | `pages/115` |
| Header, with the logo as inline SVG | `template-parts/twentytwentyfive//header` |
| Footer | `template-parts/twentytwentyfive//footer` |
| Colours, text sizes and the site's own CSS (`styles.css`) | `global-styles/6` |

The front page needs an Editor. The other three need an Administrator.

## Making a change

1. Read it with `GET <path>?context=edit` and keep a copy. Text is in `content.raw`.
2. Change only what is needed, and keep the `<!-- wp:… -->` comments: they are the blocks
   the WordPress editor works with.
3. Send the whole text back with `POST <path>` and `{"content": "…"}`. For the styles, send
   all of `settings` and `styles`.
4. Look at the live page at phone and desktop sizes, in light and dark.

To undo, restore an earlier version from the revisions in WordPress.

## Text

The site shows who Kasper is through small things people can try right away. It sells
nothing, so write plainly, as to a friend: no business phrases, and no technical details,
which belong on GitHub. Every claim must be true.

Only an app's own card says anything about that app. Keep the rest of the text, and the
search description, free of app names, technologies and claims that only hold for today's
apps, so that a new app needs nothing but a new card.

The description for search engines is the front page's excerpt: `POST pages/115` with
`{"excerpt": "…"}`, 120 to 160 characters. The plugin VS Meta Description puts it on the
page. Its settings can only be changed in WordPress itself.

## Apps

When an app opens to everyone, add it to "Spil og apps" with its Danish name and a short
description, preferably the app's own words. Leave out apps that need an invitation.

Copy an existing card: the whole `kk-card` group, with its image, heading and text. The
heading holds the link, and the CSS makes the whole card clickable. The image is the app's
own `icon.svg` as a 192 px PNG, uploaded with `POST media`.

## Design

The look follows [brand-identity](https://github.com/Kaptajn-Kasper/brand-identity): its
colour roles, text sizes, spacing and corners. WordPress can't use the npm package, so the
values are copied into the styles, and the logo into the header. Update them by hand when
the brand changes.

- Light and dark follow the visitor's system. Each colour is a `light-dark()` pair at the top
  of the CSS, which replaces WordPress's palette. Changing only the palette has no effect on
  those colours.
- The site's own classes start with `kk-`.
- Write text sizes as `calc(16px)`. WordPress shrinks a plain `16px` on small screens.
