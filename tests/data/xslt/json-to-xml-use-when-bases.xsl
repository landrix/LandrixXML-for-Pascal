<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- use-when: each expression has the static base URI of its own xml:base -->
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:text xml:base="http://a/" use-when="base-uri(json-to-xml('1')) eq 'http://a/'">A </xsl:text>
<xsl:text xml:base="http://b/" use-when="base-uri(json-to-xml('1')) eq 'http://b/'">B </xsl:text>
<xsl:text xml:base="http://c/" use-when="base-uri(parse-xml('&lt;a/>')) eq 'http://c/'">C </xsl:text>
<xsl:text xml:base="http://d/" use-when="base-uri(parse-xml('&lt;a/>')) eq 'http://d/'">D </xsl:text>
<xsl:text xml:base="http://e/" use-when="base-uri((function($s){parse-xml($s)})('&lt;a/>')) eq 'http://e/'">E </xsl:text>
<xsl:text xml:base="http://f/" use-when="base-uri((function($s){parse-xml($s)})('&lt;a/>')) eq 'http://f/'">F </xsl:text>
<xsl:text xml:base="http://b/" use-when="base-uri(json-to-xml('1')) eq 'http://b/'">B </xsl:text>
<xsl:text xml:base="http://a/" use-when="base-uri(json-to-xml('1')) eq 'http://a/'">A </xsl:text>
<xsl:text xml:base="http://a/" use-when="static-base-uri() eq 'http://a/'">S1 </xsl:text>
<xsl:text xml:base="http://b/" use-when="static-base-uri() eq 'http://b/'">S2 </xsl:text>
</xsl:template>
</xsl:stylesheet>
