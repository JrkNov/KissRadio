project('kiss-radio', ['c', 'vala'],
  version: '1.0.0',
  meson_version: '>= 0.59.0'
)

gnome = import('gnome')

dependencies = [
  dependency('gtk4'),
  dependency('libadwaita-1'),
  dependency('gstreamer-1.0')
]

resources = gnome.compile_resources(
  'kiss-resources',
  'data/resources.gresource.xml',
  source_dir: 'data'
)

executable('kiss-radio',
  ['src/main.vala', 'src/mpris.vala', resources],
  dependencies: dependencies,
  install: true
)

# Instalace .desktop souboru
install_data('data/cz.jirka.KissRadio.desktop',
  install_dir: get_option('datadir') / 'applications'
)

# Instalace SVG ikony aplikace pro GNOME Shell
install_data('Logo_Radio_Kiss.svg',
  rename: 'cz.jirka.KissRadio.svg',
  install_dir: get_option('datadir') / 'icons/hicolor/scalable/apps'
)
