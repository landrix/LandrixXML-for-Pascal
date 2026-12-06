<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <a><xsl:number value="[3, 4]" format="1.a"/></a>
      <b><xsl:number value="[5]"/></b>
      <c><xsl:number value="[[2], 7]" format="i-1"/></c>
    </out>
  </xsl:template>
</xsl:stylesheet>
