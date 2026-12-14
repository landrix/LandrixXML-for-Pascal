<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <!-- XPath 1.0 compatibility mode: a map key of no item -->
  <xsl:template match="/">
    <out><xsl:value-of select="map{(): 0} instance of map(*)"/></out>
  </xsl:template>
</xsl:stylesheet>
