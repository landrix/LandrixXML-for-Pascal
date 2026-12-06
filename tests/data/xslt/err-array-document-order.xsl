<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:value-of select="count(document(('missing-file.xml', [1])))"/></out>
  </xsl:template>
</xsl:stylesheet>
