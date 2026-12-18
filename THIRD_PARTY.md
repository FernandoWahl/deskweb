# Dados e código de terceiros

## d3-celestial (dados do céu estrelado)

`web/src/sky/starData.ts` é gerado por `scripts/make-star-data.py` a partir da pasta `data/` do pacote
[d3-celestial](https://github.com/ofrohn/d3-celestial) 0.7.35:

- estrelas até a magnitude 5 (`stars.6.json`), do catálogo XHIP, uma compilação estendida do Hipparcos
  (Anderson & Francis, 2012, VizieR V/137D);
- linhas e nomes das constelações (`constellations.lines.json` e `constellations.json`), da página de
  constelações da IAU, com ajustes do autor. Os nomes em português são nossos.

A faixa da Via Láctea não usa dados de terceiros: é calculada a partir do plano da galáxia.

```
Copyright (c) 2015, Olaf Frohn
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that
the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and the
   following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the
   following disclaimer in the documentation and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote
   products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED
WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT,
INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE
GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## astronomy-engine

Posições do sol, da lua e dos planetas, fases e eclipses: [astronomy-engine](https://github.com/cosinekitty/astronomy)
(MIT), instalado pelo npm.
