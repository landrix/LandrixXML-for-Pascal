<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:key name="k" match="i" use="[@a, @b]"/>
  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="key('k', 'y')"/></a>
      <b><xsl:value-of select="key('k', ['x', 'z'])"/></b>
      <c><xsl:value-of select="key('k', [])"/></c>
    </out>
  </xsl:template>
</xsl:stylesheet>
