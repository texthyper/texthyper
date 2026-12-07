/// <reference types="@raycast/api">

/* 🚧 🚧 🚧
 * This file is auto-generated from the extension's manifest.
 * Do not modify manually. Instead, update the `package.json` file.
 * 🚧 🚧 🚧 */

/* eslint-disable @typescript-eslint/ban-types */

type ExtensionPreferences = {
  /** Open Articles - What Enter does on an article in Search Library. */
  "openIn": "texthyper" | "original",
  /** Server - Only for a Texthyper server of your own. Leave empty for texthyper.com. */
  "server"?: string
}

/** Preferences accessible in all the extension's commands */
declare type Preferences = ExtensionPreferences

declare namespace Preferences {
  /** Preferences accessible in the `save` command */
  export type Save = ExtensionPreferences & {
  /** Browser Tabs - With Raycast's browser extension, the page's HTML goes along with the URL, so paywalled and logged-in pages are saved as you see them. Off, Texthyper fetches the URL itself. */
  "sendPageContent": boolean
}
  /** Preferences accessible in the `library` command */
  export type Library = ExtensionPreferences & {}
  /** Preferences accessible in the `highlights` command */
  export type Highlights = ExtensionPreferences & {}
  /** Preferences accessible in the `read-next` command */
  export type ReadNext = ExtensionPreferences & {}
  /** Preferences accessible in the `menu-bar` command */
  export type MenuBar = ExtensionPreferences & {
  /** Menu Bar - Off, only the icon shows in the menu bar. */
  "showCount": boolean
}
  /** Preferences accessible in the `account` command */
  export type Account = ExtensionPreferences & {}
}

declare namespace Arguments {
  /** Arguments passed to the `save` command */
  export type Save = {
  /** URL or Current Page */
  "url": string,
  /** Tags, Comma-Separated */
  "tags": string
}
  /** Arguments passed to the `library` command */
  export type Library = {}
  /** Arguments passed to the `highlights` command */
  export type Highlights = {}
  /** Arguments passed to the `read-next` command */
  export type ReadNext = {
  /** Minutes You Have */
  "minutes": string
}
  /** Arguments passed to the `menu-bar` command */
  export type MenuBar = {}
  /** Arguments passed to the `account` command */
  export type Account = {}
}

