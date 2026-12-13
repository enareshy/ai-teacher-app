"""Builds assets/data/us_catalogue.json: US STEM grades 1-12.
Grades 7-12 use OpenStax books (text from github.com/openstax, open licences).
Topics without an open book are teacher-led (Notes, Practice and Ask still work).

Usage: python3 build_us_catalogue.py <out.json> [raw_dir]
raw_dir holds <slug>.collection.xml files and mods/<module>.cnxml, downloaded from
https://raw.githubusercontent.com/openstax/<repo>/main/ (default: ./openstax_raw)."""
import json, re, sys, os, html
import xml.etree.ElementTree as ET
RAW = sys.argv[2] if len(sys.argv) > 2 else 'openstax_raw'
NS = {'col': 'http://cnx.rice.edu/collxml', 'md': 'http://cnx.rice.edu/mdml', 'c': 'http://cnx.rice.edu/cnxml'}

def mod_title(m):
    try:
        t = ET.parse(f'{RAW}/mods/{m}.cnxml').getroot().find('c:title', NS)
        return ' '.join((t.text or '').split()) if t is not None else m
    except ET.ParseError:
        return m

def mod_size(m):
    # 's': page bytes, 'i': number of pictures (for the download size shown in the app)
    try:
        text = open(f'{RAW}/mods/{m}.cnxml', encoding='utf-8').read()
    except OSError:
        return {}
    return {'s': len(text.encode('utf-8')), 'i': len(set(re.findall(r'<image[^>]*src="([^"]+)"', text)))}

LIC = {'http://creativecommons.org/licenses/by/4.0/': 'CC BY 4.0',
       'http://creativecommons.org/licenses/by-nc-sa/4.0/': 'CC BY-NC-SA 4.0'}

def book(repo, slug, short, title=None):
    root = ET.parse(f'{RAW}/{slug}.collection.xml').getroot()
    md = root.find('md:metadata', {'md': 'http://cnx.rice.edu/mdml'}) or root.find('{http://cnx.rice.edu/collxml}metadata')
    meta = root.find('{http://cnx.rice.edu/collxml}metadata')
    btitle = title or html.unescape(meta.find('md:title', NS).text)
    lic = LIC[meta.find('md:license', NS).get('url')]
    chapters = []
    def walk(node):
        for sub in node.findall('col:subcollection', NS):
            content = sub.find('col:content', NS)
            mods = content.findall('col:module', NS)
            if mods:
                chapters.append((html.unescape(sub.find('md:title', NS).text), [m.get('document') for m in mods]))
            walk(content)
    walk(root.find('col:content', NS))
    out = []
    for i, (t, mods) in enumerate(chapters, 1):
        out.append({'id': f'us-{short}-{i}', 'no': i, 'title': t,
                    'sections': [{'m': m, 't': mod_title(m), **mod_size(m)} for m in mods]})
    return {'id': f'us-{short}', 'title': btitle, 'code': slug, 'repo': f'osbooks-{repo}',
            'license': lic, 'source': 'OpenStax', 'chapterCount': len(out), 'chapters': out}

def topics(short, title, names):
    return {'id': f'us-{short}', 'title': title, 'code': None, 'repo': None, 'license': None,
            'source': None, 'chapterCount': len(names),
            'chapters': [{'id': f'us-{short}-{i}', 'no': i, 'title': n, 'sections': []} for i, n in enumerate(names, 1)]}

MATH = {
 1: ['Counting to 120', 'Addition within 20', 'Subtraction within 20', 'Tens and ones', 'Comparing numbers', 'Measuring length', 'Telling time to the half hour', 'Shapes and their parts', 'Halves and fourths', 'Sorting and simple graphs'],
 2: ['Hundreds, tens and ones', 'Adding and subtracting within 100', 'Adding and subtracting within 1000', 'Odd and even numbers', 'Measuring in inches and centimetres', 'Money: coins and bills', 'Time to five minutes', 'Picture graphs and bar graphs', 'Shapes, halves, thirds and fourths', 'Arrays and repeated addition'],
 3: ['Multiplication facts', 'Division facts', 'Properties of multiplication', 'Place value and rounding', 'Fractions on a number line', 'Equivalent and comparing fractions', 'Area', 'Perimeter', 'Time and elapsed time', 'Mass and liquid volume', 'Data and scaled graphs', 'Quadrilaterals'],
 4: ['Place value to one million', 'Multi-digit multiplication', 'Long division', 'Factors and multiples', 'Equivalent fractions', 'Adding and subtracting fractions', 'Multiplying a fraction by a whole number', 'Decimals and fractions', 'Angles and measuring angles', 'Lines and symmetry', 'Measurement conversions', 'Number and shape patterns'],
 5: ['Powers of ten and place value', 'Decimal operations', 'Multiplying whole numbers', 'Dividing whole numbers', 'Adding and subtracting fractions', 'Multiplying fractions', 'Dividing with unit fractions', 'Volume', 'The coordinate plane', 'Classifying shapes', 'Numerical expressions', 'Line plots'],
 6: ['Ratios and rates', 'Percentages', 'Dividing fractions', 'Decimals and multi-digit operations', 'Negative numbers and the number line', 'Expressions and exponents', 'One-step equations', 'Inequalities', 'Area of polygons', 'Surface area and volume', 'Statistical questions and data', 'Mean, median and spread'],
}
SCI = {
 1: ['Light and shadows', 'Sound and vibration', 'Plant parts and what they do', 'Animal parents and young', 'How animals survive', 'Sun, moon and stars', 'Day and night'],
 2: ['Properties of materials', 'Solids and liquids', 'Heating and cooling', 'What plants need', 'Seeds and pollination', 'Habitats and living things', 'How land changes', 'Water on Earth'],
 3: ['Forces and motion', 'Magnets', 'Life cycles', 'Traits and inheritance', 'Adaptations and survival', 'Fossils', 'Weather and climate', 'Natural hazards'],
 4: ['Energy and its forms', 'Speed and collisions', 'Waves', 'Light and how we see', 'Plant and animal structures', 'Senses and the brain', 'Rocks and landforms', 'Earthquakes and volcanoes', 'Natural resources'],
 5: ['Matter is made of particles', 'Mixtures and solutions', 'Chemical changes', 'Gravity', 'Food chains and food webs', 'How plants make food', 'The water cycle', 'Earth spheres', 'Sun, stars and shadows', 'Protecting Earth'],
 6: ['Cells: the units of life', 'Body systems', 'Weather and the atmosphere', 'Climate and ocean currents', 'The water cycle in depth', 'Thermal energy and heat transfer', 'Earth\'s layers and plate tectonics', 'Rocks and the rock cycle', 'Engineering design'],
 7: ['Atoms and molecules', 'Chemical reactions', 'Conservation of mass', 'Ecosystems and energy flow', 'Cycling of matter in ecosystems', 'Photosynthesis and respiration', 'Earth\'s resources', 'Human impact on the environment', 'Natural hazards and risk'],
 8: ['Forces and Newton\'s laws', 'Energy: kinetic and potential', 'Electric and magnetic forces', 'Waves and information', 'Genes and inheritance', 'Natural selection', 'Evidence for evolution', 'The solar system and gravity', 'Earth\'s history and fossils'],
}

def grade(n, subjects):
    return {'class': n, 'subjects': [{'name': name, 'books': books} for name, books in subjects]}

grades = []
for g in range(1, 7):
    grades.append(grade(g, [('Mathematics', [topics(f'math{g}', f'Grade {g} Math topics', MATH[g])]),
                            ('Science', [topics(f'sci{g}', f'Grade {g} Science topics', SCI[g])])]))
grades.append(grade(7, [('Mathematics', [book('prealgebra-bundle', 'prealgebra-2e', 'prealg')]),
                        ('Science', [topics('sci7', 'Grade 7 Science topics', SCI[7])])]))
grades.append(grade(8, [('Mathematics', [book('prealgebra-bundle', 'elementary-algebra-2e', 'alg1')]),
                        ('Science', [topics('sci8', 'Grade 8 Science topics', SCI[8])])]))
grades.append(grade(9, [('Mathematics', [book('prealgebra-bundle', 'intermediate-algebra-2e', 'alg2')]),
                        ('Biology', [book('biology-bundle', 'concepts-biology', 'cbio')])]))
grades.append(grade(10, [('Mathematics', [book('college-algebra-bundle', 'algebra-and-trigonometry-2e', 'algtrig')]),
                         ('Chemistry', [book('chemistry-bundle', 'chemistry-2e', 'chem')])]))
grades.append(grade(11, [('Mathematics', [book('college-algebra-bundle', 'precalculus-2e', 'precalc')]),
                         ('Physics', [book('physics', 'physics', 'phys')]),
                         ('Statistics', [book('statistics', 'statistics', 'stats')])]))
grades.append(grade(12, [('Mathematics', [book('calculus-bundle', 'calculus-volume-1', 'calc1')]),
                         ('Biology', [book('biology-bundle', 'biology-ap-courses-2e', 'apbio', 'Biology for AP Courses 2e')]),
                         ('Astronomy', [book('astronomy', 'astronomy-2e', 'astro')]),
                         ('Computer Science', [book('introduction-python-programming', 'introduction-python-programming', 'python')])]))
data = {'curriculum': 'us', 'name': 'US STEM', 'source': 'OpenStax (Rice University), openstax.org',
        'classes': grades}
json.dump(data, open(sys.argv[1], 'w'), ensure_ascii=False, separators=(',', ':'))
ids = [c['id'] for g in grades for s in g['subjects'] for b in s['books'] for c in b['chapters']]
assert len(ids) == len(set(ids))
print(len(ids), 'chapters', sum(1 for g in grades for s in g['subjects'] for b in s['books'] if b['repo']), 'books', os.path.getsize(sys.argv[1]), 'bytes')
