<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a parameter document with an invalid value: SEPM0017 -->
<xsl:template match="/">
  <xsl:result-document parameter-document="_parameter-document-bad.xml"><a/></xsl:result-document>
</xsl:template>
</xsl:stylesheet>
