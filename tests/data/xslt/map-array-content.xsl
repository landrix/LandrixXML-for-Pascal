<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<!-- arrays in result trees and atomized values are their members, flattened -->
<xsl:template match="/">
<out><a><xsl:value-of select="[1, [2, 3]], [], 4" separator="|"/></a>
<b x="{[1, [2]], ['z']}"><xsl:attribute name="y" select="['p', 'q']" separator="-"/></b>
<c><xsl:text expand-text="yes">{[1, 2]}|{[]}|{["a", ["b"]]}</xsl:text></c>
<d><xsl:sequence select="[1, (2, 3)], [/doc/x]"/></d>
<e><xsl:copy-of select="[/doc/x/@k, [/doc/x]]"/></e>
<f><xsl:for-each select="3, 1, 2"><xsl:sort select="[.]"/><xsl:value-of select="."/></xsl:for-each><xsl:perform-sort select="('b', 'a')"><xsl:sort select="[.]"/></xsl:perform-sort></f>
<g><xsl:for-each-group select="[1, 2], [1, 2], [3]" group-by="."><k><xsl:value-of select="current-grouping-key(), count(current-group())"/></k></xsl:for-each-group></g>
<h><xsl:processing-instruction name="p" select="['x', 1]"/><xsl:comment select="[1, 2]"/><xsl:element name="{['e']}"/></h>
<i><xsl:value-of select="data([1, [2, 3]]), string-join(['a', 'b']), [1, 2] = 2, ['a'] eq 'a', deep-equal(map{1: [2]}, map{1: [2]})"/></i>
<j><xsl:analyze-string select="['ab']" regex="b"><xsl:matching-substring>B</xsl:matching-substring></xsl:analyze-string><xsl:value-of select="format-number([1.5], '0.0'), ['x'] || 'y', concat([1], 2)"/></j>
<k><xsl:for-each select="[1, 2], map{}"><xsl:value-of select="position(), last()"/>;</xsl:for-each><xsl:for-each select="[1, 2], map{'x': 3}"><xsl:value-of select="?*"/>;</xsl:for-each></k>
<l><xsl:sequence select="map:get(map{1: /doc}, 1)/x"/></l>
</out>
</xsl:template>
</xsl:stylesheet>
