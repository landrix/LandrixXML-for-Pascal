<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- item-separator="#absent" means absent (XSLT 3.0 26.1): atomic values
     separated by a space; on xsl:result-document it overrides the
     format's separator -->
<xsl:output method="text" item-separator="#absent"/>
<xsl:output name="f" method="text" item-separator="+"/>
<xsl:template match="/">
  <xsl:result-document format="f" item-separator="#absent">
    <xsl:sequence select="1 to 3"/>
  </xsl:result-document>
</xsl:template>
</xsl:stylesheet>
