<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a zero-length string as the content of an element in
     xsl:where-populated makes no child: the element is deemed empty -->
<xsl:template match="/">
  <out>
    <xsl:where-populated>
      <atomic><xsl:sequence select="''"/></atomic>
      <text><xsl:value-of select="''"/></text>
      <kept><xsl:sequence select="'k'"/></kept>
    </xsl:where-populated>
  </out>
</xsl:template>
</xsl:stylesheet>
