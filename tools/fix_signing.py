"""Firma el APK de release con la clave guardada en los Secrets del repo.

La clave ya no vive en el repositorio (antes: tools/debug.keystore, pública).
El workflow escribe android/app/release.keystore desde el secret
RELEASE_KEYSTORE_B64 y pasa la contraseña en RELEASE_KEYSTORE_PASSWORD.
"""
import os, re, sys

pw = os.environ.get('RELEASE_KEYSTORE_PASSWORD', '')
alias = os.environ.get('RELEASE_KEY_ALIAS', 'rockplay')
if not pw or not os.path.exists('android/app/release.keystore'):
    print('::error::Falta la clave de firma (secrets RELEASE_KEYSTORE_B64 y '
          'RELEASE_KEYSTORE_PASSWORD). Ver README, sección «Firma».')
    sys.exit(1)

kts = 'android/app/build.gradle.kts'
groovy = 'android/app/build.gradle'

if os.path.exists(kts):
    p = kts
    s = open(p).read()
    block = f'''    signingConfigs {{
        create("rp") {{
            storeFile = file("release.keystore")
            storePassword = "{pw}"
            keyAlias = "{alias}"
            keyPassword = "{pw}"
        }}
    }}
'''
    new, n = re.subn(r'signingConfigs\.getByName\("debug"\)', 'signingConfigs.getByName("rp")', s)
else:
    p = groovy
    s = open(p).read()
    block = f'''    signingConfigs {{
        rp {{
            storeFile file("release.keystore")
            storePassword "{pw}"
            keyAlias "{alias}"
            keyPassword "{pw}"
        }}
    }}
'''
    new, n = re.subn(r'signingConfigs\.debug', 'signingConfigs.rp', s)

if n == 0:
    print('NO se encontro la firma de release en', p)
    sys.exit(1)
i = new.index('buildTypes')
new = new[:i] + block[4:] + '    ' + new[i:]
open(p, 'w').write(new)
print('Firma de release aplicada en', p)
