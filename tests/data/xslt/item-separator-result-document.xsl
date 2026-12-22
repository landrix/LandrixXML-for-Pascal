<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- item-separator of xsl:result-document (the principal result) takes
     precedence over the one of xsl:output -->
<xsl:output method="text" item-separator=","/>
<xsl:template match="/">
  <xsl:result-document item-separator="-">
    <xsl:sequence select="1 to 3"/>
  </xsl:result-document>
</xsl:template>
</xsl:stylesheet>
