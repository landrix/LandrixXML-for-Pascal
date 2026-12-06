<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:for-each-group select="1 to 6" group-by="[. mod 2, . mod 3]">
        <by key="{current-grouping-key()}"><xsl:value-of select="current-group()"/></by>
      </xsl:for-each-group>
      <xsl:for-each-group select="1 to 6" group-adjacent="[. idiv 3]">
        <adjacent key="{current-grouping-key()}"><xsl:value-of select="current-group()"/></adjacent>
      </xsl:for-each-group>
    </out>
  </xsl:template>
</xsl:stylesheet>
