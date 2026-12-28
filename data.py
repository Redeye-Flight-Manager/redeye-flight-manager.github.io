# Copies the app's data files into the web game's folder. Run it from anywhere after changing
# the airports, the land shapes or the earth pictures in ios/Redeye/Redeye/Data.
#
# The two land-shape files are binary. The web game carries them as text inside shapes.json,
# because some places that host web pages will not hand out files ending in .bin.
import base64, json, os, shutil

here = os.path.dirname(os.path.abspath(__file__))
app = os.path.join(here, '..', 'ios', 'Redeye', 'Redeye', 'Data')
web = os.path.join(here, '..', 'docs', 'data')

for name in ('airports.json', 'earth-day.jpg', 'earth-night.jpg'):
    shutil.copyfile(os.path.join(app, name), os.path.join(web, name))

def packed(name):
    with open(os.path.join(app, name), 'rb') as f:
        return base64.b64encode(f.read()).decode()

shapes = {
    'about': "The shapes of the world's land and borders, from Natural Earth (public domain), in two levels of detail. "
             "Each is the app's own binary file, written here as base64.",
    'coarse': packed('world110.bin'),
    'fine': packed('world50.bin'),
}
with open(os.path.join(web, 'shapes.json'), 'w') as f:
    json.dump(shapes, f)
print('data copied to docs/data')
