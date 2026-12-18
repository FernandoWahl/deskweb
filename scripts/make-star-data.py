#!/usr/bin/env python3
# Gera web/src/sky/starData.ts a partir da pasta data/ do pacote d3-celestial (npm pack d3-celestial@0.7.35).
# Uso: python3 scripts/make-star-data.py <pasta package/data do d3-celestial>
import json, os, sys
PT = {
'And':'Andrômeda','Ant':'Máquina Pneumática','Aps':'Ave-do-Paraíso','Aqr':'Aquário','Aql':'Águia','Ara':'Altar','Ari':'Áries',
'Aur':'Cocheiro','Boo':'Boieiro','Cae':'Cinzel','Cam':'Girafa','Cnc':'Câncer','CVn':'Cães de Caça','CMa':'Cão Maior',
'CMi':'Cão Menor','Cap':'Capricórnio','Car':'Quilha','Cas':'Cassiopeia','Cen':'Centauro','Cep':'Cefeu','Cet':'Baleia',
'Cha':'Camaleão','Cir':'Compasso','Col':'Pomba','Com':'Cabeleira de Berenice','CrA':'Coroa Austral','CrB':'Coroa Boreal',
'Crv':'Corvo','Crt':'Taça','Cru':'Cruzeiro do Sul','Cyg':'Cisne','Del':'Golfinho','Dor':'Dourado','Dra':'Dragão',
'Equ':'Cavalo Menor','Eri':'Erídano','For':'Fornalha','Gem':'Gêmeos','Gru':'Grou','Her':'Hércules','Hor':'Relógio',
'Hya':'Hidra','Hyi':'Hidra Macho','Ind':'Índio','Lac':'Lagarto','Leo':'Leão','LMi':'Leão Menor','Lep':'Lebre',
'Lib':'Libra','Lup':'Lobo','Lyn':'Lince','Lyr':'Lira','Men':'Mesa','Mic':'Microscópio','Mon':'Unicórnio','Mus':'Mosca',
'Nor':'Esquadro','Oct':'Oitante','Oph':'Serpentário','Ori':'Órion','Pav':'Pavão','Peg':'Pégaso','Per':'Perseu',
'Phe':'Fênix','Pic':'Pintor','Psc':'Peixes','PsA':'Peixe Austral','Pup':'Popa','Pyx':'Bússola','Ret':'Retículo',
'Sge':'Flecha','Sgr':'Sagitário','Sco':'Escorpião','Scl':'Escultor','Sct':'Escudo','Ser':'Serpente','Sex':'Sextante',
'Tau':'Touro','Tel':'Telescópio','Tri':'Triângulo','TrA':'Triângulo Austral','Tuc':'Tucano','UMa':'Ursa Maior',
'UMi':'Ursa Menor','Vel':'Vela','Vir':'Virgem','Vol':'Peixe Voador','Vul':'Raposa',
}

# Em inglês as constelações são chamadas pelo nome latino; exceção para as conhecidas pelo nome popular.
EN = {'Cru': 'Southern Cross'}

d = sys.argv[1].rstrip('/') + '/'
out = os.path.join(os.path.dirname(__file__), '..', 'web', 'src', 'sky', 'starData.ts')
ra = lambda x: round(x + 360 if x < 0 else x, 2)
def cls(bv):
    try: b = float(bv)
    except: return 2
    for i, lim in enumerate((-0.1, 0.15, 0.45, 0.7, 1.2)):
        if b < lim: return i
    return 5
stars = sorted((f for f in json.load(open(d+'stars.6.json'))['features'] if f['properties']['mag'] <= 5.0), key=lambda f: f['properties']['mag'])
flat = []
for f in stars:
    x, y = f['geometry']['coordinates']
    flat += [ra(x), round(y, 2), round(f['properties']['mag'], 2), cls(f['properties']['bv'])]
names = {f['id']: f for f in json.load(open(d+'constellations.json'))['features']}
lines = json.load(open(d+'constellations.lines.json'))['features']
missing = [f['id'] for f in lines if f['id'] not in PT]
assert not missing, missing
def num(v): return ('%g' % v)
L = []
L.append('// Gerado de d3-celestial 0.7.35 (BSD-3-Clause, Olaf Frohn): estrelas do XHIP (Hipparcos) até a magnitude 5,')
L.append('// linhas das constelações da IAU. Ver THIRD_PARTY.md. Não editar à mão: o script está descrito lá.')
L.append('')
L.append('/** Estrelas por brilho (mais brilhante primeiro), 4 números cada: AR (graus, J2000), declinação, magnitude e')
L.append(' *  classe de cor (0 = B azulada ... 5 = M avermelhada, na ordem de STAR_COLORS). */')
L.append('export const STARS: readonly number[] = [' + ','.join(num(v) for v in flat) + ']')
L.append('')
L.append('export interface ConstellationData {')
L.append('  id: string')
L.append('  /** Nome por idioma (pt, en, es, la). */')
L.append('  name: { pt: string; en: string; es: string; la: string }')
L.append('  /** Onde vai o nome: AR e declinação. */')
L.append('  label: [number, number]')
L.append('  /** Traços: cada um é uma lista plana de AR, declinação. */')
L.append('  lines: number[][]')
L.append('}')
L.append('')
L.append('export const CONSTELLATIONS: readonly ConstellationData[] = [')
for f in lines:
    cid = f['id']; p = names[cid]['properties']; lab = names[cid]['geometry']['coordinates']
    segs = [[v for pt in seg for v in (ra(pt[0]), round(pt[1], 2))] for seg in f['geometry']['coordinates']]
    nm = {'pt': PT[cid], 'en': EN.get(cid, p['name']), 'es': p['es'].replace('\u2005', ' '), 'la': p['name']}
    L.append('  { id: %s, name: %s, label: [%s, %s], lines: %s },' % (json.dumps(cid), json.dumps(nm, ensure_ascii=False).replace('"pt"','pt').replace('"en"','en').replace('"es"','es').replace('"la"','la'), num(ra(lab[0])), num(lab[1]), json.dumps(segs).replace(' ', '')))
L.append(']')
open(out, 'w').write('\n'.join(L) + '\n')
print(len(stars), len(lines))
