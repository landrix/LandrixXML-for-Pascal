<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="[1, 2], 3" separator="-"/></a>
      <b><xsl:value-of select="[1, [2, 3]], []" separator=","/></b>
      <c x="{[1, (2, 3)], 4}" y="{[]}"/>
      <d><xsl:attribute name="z" select="[1, 2], ['a']" separator="|"/></d>
      <e><xsl:comment select="[1, 2]"/></e>
      <f><xsl:sequence select="[1, 2], 3"/></f>
      <g><xsl:value-of select="[]"/></g>
    </out>
  </xsl:template>
</xsl:stylesheet>
