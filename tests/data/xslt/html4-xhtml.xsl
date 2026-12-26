<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- HTML 4: elements in the XHTML namespace are written as XML, a
     Content-Type meta all the same -->
<xsl:output method="html" html-version="4.0"/>
<xsl:template match="/">
<html xmlns="http://www.w3.org/1999/xhtml" lang="de"><head><meta http-equiv="Content-Type" content="y"/><title>t</title></head><body><p>a<br/>b</p><p/><script>a&lt;b</script><input checked="checked"/><a href="&#228;">x</a></body></html>
</xsl:template>
</xsl:stylesheet>
