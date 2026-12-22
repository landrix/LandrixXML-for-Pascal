<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- item-separator with the xml method: the separator between every two
     items of the raw result (Serialization 3.1 section 2), nodes too -->
<xsl:output method="xml" item-separator="|" omit-xml-declaration="yes"/>
<xsl:template match="/">
  <a/>x<b/><xsl:sequence select="1, 2"/><xsl:value-of select="3"/><xsl:text>t</xsl:text>
  <xsl:comment>c</xsl:comment><xsl:copy-of select="/, /"/>
</xsl:template>
</xsl:stylesheet>
