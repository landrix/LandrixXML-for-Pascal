<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- no output method given, an html root element in the XHTML namespace,
     the principal module of version 1.0: the implicit result is written
     with the xml method (version 2.0: xhtml, case xhtml-default) -->
<xsl:output encoding="UTF-8"/>
<xsl:template match="/">
<html xmlns="http://www.w3.org/1999/xhtml"><head><title>t</title></head><body><p>a<br/><a href="&#228;">b</a></p><p/></body></html>
</xsl:template>
</xsl:stylesheet>
