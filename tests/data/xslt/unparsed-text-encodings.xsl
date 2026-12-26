<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- the single-byte encodings by their names and aliases;
     _text-cp1252.txt: 41 80 9F A4 BE E4 FF 0D 0A 42; _text-cp1252-bad.txt:
     41 81 42 (81 is not defined in Windows-1252) -->
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:for-each select="tokenize('windows-1252 CP1252 cp5348 ibm-1252 ibm1252 ISO-8859-15 iso8859-15 ISO_8859-15 iso8859_15 iso8859_15_fdis 8859_15 latin9 Latin-9 l9 latin0 csisolatin0 csisolatin9 csiso885915 ibm923 ibm-923 cp923 923', ' ')">
<xsl:value-of select="., string-to-codepoints(unparsed-text('_text-cp1252.txt', .)), unparsed-text-available('_text-cp1252-bad.txt', .)"/><xsl:text>
</xsl:text></xsl:for-each>
<xsl:for-each select="tokenize('US-ASCII ascii iso646-us iso-ir-6 ANSI_X3.4-1968 ansi_x3.4-1986 iso_646.irv:1991 iso_646.irv:1983 us ibm367 cp367 csascii 646 ascii7 x-cp1252 1252 ansi default', ' ')">
<xsl:value-of select="., unparsed-text-available('_common.xsl', .), unparsed-text-available('_text-cp1252.txt', .)"/><xsl:text>
</xsl:text></xsl:for-each>
</xsl:template>
</xsl:stylesheet>
