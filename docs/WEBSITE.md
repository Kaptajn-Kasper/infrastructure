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
| Front page, in Danish, with its own logo, footer, drawings and CSS | `pages/115` |
| Header, on other pages | `template-parts/twentytwentyfive//header` |
| Footer, on other pages | `template-parts/twentytwentyfive//footer` |
| Font, and the look of other pages (`styles.css`) | `global-styles/6` |

All four need an Administrator: WordPress removes the front page's CSS and drawings if
someone with fewer rights saves it.

The front page hides the header and footer from the theme, so changing those does not
change the front page.

## Making a change

1. Read it with `GET <path>?context=edit` and keep a copy. Text is in `content.raw`.
2. Change only what is needed, and keep the `<!-- wp:… -->` comments: they are the blocks
   the WordPress editor works with.
3. Send the whole text back with `POST <path>` and `{"content": "…"}`. For the styles, send
   all of `settings` and `styles`.
4. Look at the live page at phone and desktop sizes, in light and dark.

For a larger change, make a draft first: `POST pages` with `"status": "draft"`. Only people
logged in to WordPress can see it, at `/?page_id=<id>&preview=true`. Copy its content to
`pages/115` once it is approved.

To undo, restore an earlier version from the revisions in WordPress.

## Text

The site shows who Kasper is through small things people can try right away. It sells
nothing, so write plainly, as to a friend: no business phrases, and no technical details,
which belong on GitHub. Every claim must be true.

Only an app's own island says anything about that app. Keep the rest of the text, and the
search description, free of app names, technologies and claims that only hold for today's
apps, so that a new app needs nothing but a new island.

The description for search engines is the front page's excerpt: `POST pages/115` with
`{"excerpt": "…"}`, 120 to 160 characters. The plugin VS Meta Description puts it on the
page. Its settings can only be changed in WordPress itself.

## Apps

When an app opens to everyone, add it to "Spil og apps" with its Danish name and a short
description, preferably the app's own words. Leave out apps that need an invitation.

Copy an existing island: the whole `kk-island` group, with its image, heading and text. Put
it beside the others, inside `kk-islands`. The heading holds the link, and the CSS makes the
whole island clickable. The image is the app's own `icon.svg` as a 192 px PNG, uploaded with
`POST media`.

The CSS does the rest: it gives each island one of four shapes, joins the sea around them and
draws the dotted route. The layout is tested with 1 to 8 apps.

## Design

The front page is a sea chart: the apps are islands, and a lighthouse stands on the coast.
In dark mode it is night, and the lighthouse is lit. The design is on
[this canvas](https://claude.ai/code/artifact/0349242e-6148-47ea-91b1-fff6590427a3), which
only its owner can open.

Colours, font and logo come from
[brand-identity](https://github.com/Kaptajn-Kasper/brand-identity). WordPress can't use the
npm package, so they are copied into the page. Update them by hand when the brand changes.
The sea also uses shades between the brand's teals.

- The CSS is in the HTML block at the top of the page. The WordPress editor may show the page
  without it, so judge the look in a preview.
- Light and dark follow the visitor's system. Each colour is a `light-dark()` pair at the top
  of the CSS.
- From 900 px wide the layout changes from phone to desktop, with two islands in a row. From
  1320 px there are three.
- The page's own classes start with `kk-`.
- No JavaScript, and nothing loaded from other sites: drawings are inline SVG or in the CSS.
- In `global-styles/6`, write text sizes as `calc(16px)`. WordPress shrinks a plain `16px` on
  small screens.
