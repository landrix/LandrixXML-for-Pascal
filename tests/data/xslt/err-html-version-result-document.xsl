<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- html-version of xsl:result-document computed at run time: not a decimal XTDE0030 -->
<xsl:template match="/">
  <xsl:result-document method="xhtml" html-version="{string(current-date() gt xs:date('2000-01-01'))}"><html/></xsl:result-document>
</xsl:template>
</xsl:stylesheet>
