<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:for-each-group select="1 to 6" group-adjacent="[., 1]">
        <adjacent><xsl:value-of select="current-group()"/></adjacent>
      </xsl:for-each-group>
    </out>
  </xsl:template>
</xsl:stylesheet>
