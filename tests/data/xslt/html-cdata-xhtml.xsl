<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- cdata-section-elements with the html method: elements of a namespace,
     but not of the XHTML namespace in HTML5, where they are HTML elements
     (Saxon difference: html-cdata-xhtml) -->
<xsl:output method="html" html-version="5" indent="no" cdata-section-elements="script p Q{http://www.w3.org/1999/xhtml}p Q{urn:d}data Q{http://www.w3.org/2000/svg}style"/>
<xsl:template match="/">
<html><body><script>a &lt; b</script><p>a &lt; b</p><p xmlns="http://www.w3.org/1999/xhtml">c &lt; d</p><d:data xmlns:d="urn:d">x &lt; y ]]&gt; z</d:data><svg xmlns="http://www.w3.org/2000/svg"><style>a &gt; b</style></svg></body></html>
</xsl:template>
</xsl:stylesheet>
