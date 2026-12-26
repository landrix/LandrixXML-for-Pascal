<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- as backwards-xhtml-default with an xsl:result-document: xhtml -->
<xsl:template match="/">
<xsl:result-document><html xmlns="http://www.w3.org/1999/xhtml"><head><title>t</title></head><body><p>a<br/><a href="&#228;">b</a></p><p/></body></html></xsl:result-document>
</xsl:template>
</xsl:stylesheet>
