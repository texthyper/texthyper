# Be sure to restart your server when you modify this file.

Mime::Type.register "application/epub+zip", :epub
Mime::Type.register "text/markdown", :md unless Mime[:md]
