<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- the xhtml method with an html-version other than 5: XHTML 1.0
     (<br />, embed among the empty elements, no document type) -->
<xsl:output method="xhtml" html-version="4.01"/>
<xsl:template match="/">
  <html xmlns="http://www.w3.org/1999/xhtml"><body><br/><embed/><wbr/><basefont/></body></html>
</xsl:template>
</xsl:stylesheet>
