<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- the same in HTML 4: every element of a namespace -->
<xsl:output method="html" html-version="4.01" indent="no" cdata-section-elements="p Q{http://www.w3.org/1999/xhtml}p Q{urn:d}data"/>
<xsl:template match="/">
<html><body><p>a &lt; b</p><p xmlns="http://www.w3.org/1999/xhtml">c &lt; d</p><d:data xmlns:d="urn:d">x &lt; y</d:data></body></html>
</xsl:template>
</xsl:stylesheet>
