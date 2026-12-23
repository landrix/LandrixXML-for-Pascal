<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:number start-at (XSLT 3.0 12.1): the numbers start at its integers instead of 1, one per
     level, the last for the further levels (a, b), more than there are levels (c), an attribute
     value template (d), with level="any" and "single" (d, e), with value (f, g), below 1: zero in
     every token and a number below 0 as the plain integer (h, i, j), grouping and ordinals (k) -->
<xsl:param name="first" select="5"/>
<xsl:template match="/"><out>
<xsl:for-each select="//p"><p>
<a><xsl:number level="multiple" count="ch|s|p" format="1.1.1" start-at="0"/></a>
<b><xsl:number level="multiple" count="ch|s|p" format="1.a.i" start-at="10 0"/></b>
<c><xsl:number level="multiple" count="ch|s|p" start-at="3 0 0 7"/></c>
<d><xsl:number level="any" start-at="{$first}"/></d>
<e><xsl:number start-at="100" format="(1)"/></e>
<f><xsl:number value="position(), 7" start-at="0	100"/></f>
<h><xsl:number level="multiple" count="ch|s|p" format="A.a.I" start-at="0 -1 0"/></h>
<i><xsl:number start-at="-1"/></i>
</p></xsl:for-each>
<g><xsl:number value="41" start-at="{$first + 5}" format="001"/></g>
<j><xsl:number value="5" start-at="-10" format="a"/>,<xsl:number value="0" start-at="0" format="001"/></j>
<k><xsl:number value="999" start-at="1002" grouping-separator="," grouping-size="3"/>,<xsl:number
  value="1" start-at="3" ordinal="yes"/></k>
</out></xsl:template>
</xsl:stylesheet>
